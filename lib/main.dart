import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/api/install_identity.dart';
import 'firebase_options.dart';
import 'platform/ads/ad_gate_store_impl.dart';
import 'platform/ads/ad_service.dart' show FakeAdService;
import 'platform/ads/ad_service_impl.dart';
import 'platform/analytics/debug_print_analytics_impl.dart';
import 'platform/analytics/firebase_analytics_impl.dart';
import 'platform/audio/audio_service_impl.dart';
import 'platform/audio/soloud_engine_impl.dart';
import 'platform/auth/auth_service.dart';
import 'platform/auth/auth_service_impl.dart';
import 'platform/crash/breadcrumb_analytics.dart';
import 'platform/crash/crash_reporter.dart';
import 'platform/crash/crashlytics_impl.dart';
import 'platform/display/display_service_impl.dart';
import 'platform/haptics/haptic_service_impl.dart';
import 'platform/iap/openiap_store_adapter_impl.dart';
import 'platform/iap/pending_verifications.dart';
import 'platform/iap/purchase_service_impl.dart';
import 'platform/notifications/notification_service_impl.dart';
import 'platform/push/push_service_impl.dart';
import 'platform/store_listing/store_listing_service_impl.dart';
import 'state/app_providers.dart';
import 'state/data_providers.dart';
import 'state/diagnostics_bridge.dart';
import 'state/entitlement_providers.dart';
import 'state/platform_bridge.dart';
import 'state/platform_providers.dart';
import 'state/push_controller.dart';
import 'state/reminder_controller.dart';
import 'state/reminder_policy.dart';
import 'state/session_controller.dart';
import 'ui/demo/demo_driver.dart' show kDemoMode;
import 'ui/demo/demo_settings.dart';
import 'ui/l10n/app_languages.dart';
import 'ui/l10n/generated/app_localizations.dart';
import 'ui/theme/jw_fonts.dart';
import 'ui/theme/jw_tokens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait only, phones and tablets (docs/ARCHITECTURE.md §0).
  unawaited(SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]));
  registerFontLicenses();
  // Profiling (tool/perf/trace.py): name every widget build in the timeline.
  if (kDemoMode && const bool.fromEnvironment('JW_TRACE')) {
    debugProfileBuildsEnabled = true;
    debugProfileBuildsEnabledUserWidgets = true;
  }

  // Everything here is local (asset, disk, Firebase config); nothing waits on
  // the network. The backend session starts in the background below.
  // A missing config.env must not stop the app: the defaults below apply,
  // and the failure is reported once Crashlytics is up.
  (Object, StackTrace)? envError;
  try {
    // TEMP: config.env, not .env, until flutter/flutter#196444 ships (Android drops dotfile assets).
    await dotenv.load(fileName: 'config.env');
  } catch (e, st) {
    debugPrint('startup: config.env not loaded: $e');
    envError = (e, st);
  }
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  }
  // Crashlytics + Analytics collect in release builds only (ARCHITECTURE §0).
  final CrashReporter crash = await installCrashReporting() ? CrashlyticsReporter() : DebugPrintCrashReporter();
  if (envError case (final e, final st)) crash.recordNonFatal(e, st, reason: 'startup_env');
  try {
    await _start(crash);
  } catch (e, st) {
    // Start-up died before runApp: the player sees nothing, so it is fatal.
    if (kReleaseMode) await FirebaseCrashlytics.instance.recordError(e, st, reason: 'startup', fatal: true);
    rethrow;
  }
}

Future<void> _start(CrashReporter crash) async {
  unawaited(FirebaseAnalyticsImpl.configureCollection());
  final prefs = await SharedPreferences.getInstance();
  final identity = await InstallIdentity.load();
  crash
    ..setUserId(identity.installId) // anonymous install id, never the account
    ..setKey(CrashKeys.locale, identity.locale);
  final env = dotenv.isInitialized ? dotenv.env : const <String, String>{};

  final config = AppConfig(
    apiBaseUrl: kReleaseMode
        ? env['PROD_API_BACKEND_URL'] ?? 'https://jadewell.pranta.dev/api/v1'
        : env['DEV_API_BACKEND_URL'] ?? 'http://127.0.0.1:8393/api/v1',
    googleWebClientId: _nonEmpty(env['GOOGLE_WEB_CLIENT_ID']),
  );
  final analytics = BreadcrumbAnalytics(kReleaseMode ? FirebaseAnalyticsImpl() : DebugPrintAnalytics(), crash);

  final container = ProviderContainer(
    // docs/ARCHITECTURE.md §4 rule 2: no automatic retries by default.
    retry: (_, _) => null,
    overrides: [
      appConfigProvider.overrideWithValue(config),
      sharedPreferencesProvider.overrideWithValue(prefs),
      installIdentityProvider.overrideWithValue(identity),
      installDateProvider.overrideWithValue(identity.installedAt),
      crashReporterProvider.overrideWithValue(crash),
      authServiceProvider.overrideWithValue(FirebaseAuthServiceImpl(googleWebClientId: config.googleWebClientId)),
      analyticsProvider.overrideWithValue(analytics),
      audioProvider.overrideWithValue(AudioServiceImpl(SoLoudAudioEngine())),
      hapticsProvider.overrideWithValue(HapticServiceImpl()),
      displayServiceProvider.overrideWithValue(RefreshRateDisplayService()),
      // App updates, reviews and the store link.
      if (!kDemoMode)
        storeListingProvider.overrideWithValue(
          PlayStoreListingService(packageName: 'com.pranta.jadewell', appStoreId: '6837629101'),
        ),
      // Daily-board reminder and server pushes (never in demo mode).
      if (!kDemoMode) ...[
        notificationServiceProvider.overrideWith(
          (ref) => LocalNotificationService(
            channelName: () => _l10n(ref).reminderChannelName,
            channelDescription: () => _l10n(ref).reminderChannelDescription,
            pushChannelName: () => _l10n(ref).pushChannelName,
            pushChannelDescription: () => _l10n(ref).pushChannelDescription,
            accent: JwColors.light.accent,
            errors: crash,
          ),
        ),
        pushServiceProvider.overrideWithValue(FirebasePushService(errors: crash)),
        appLanguageCodeProvider.overrideWith((ref) => () => _l10n(ref).localeName),
        reminderTextsProvider.overrideWith(
          (ref) =>
              (message, streak) => _reminderTexts(_l10n(ref), message, streak),
        ),
      ],
      // Demo mode (profile runs, docs/PERFORMANCE.md): no ads, and progress,
      // stats and dailies stay in memory, so the self-playing app never
      // touches the player's data, the outbox or the leaderboards.
      if (kDemoMode)
        adServiceProvider.overrideWith((ref) => FakeAdService(adsRemoved: true, privacyOptionsRequired: false))
      else
        adServiceProvider.overrideWith((ref) {
          final ads = AdServiceImpl(store: SharedPrefsAdGateStore(prefs), analytics: ref.watch(analyticsProvider));
          ref.onDispose(ads.dispose);
          return ads;
        }),
      settingsRepositoryProvider.overrideWith((ref) {
        final saved = ref.watch(driftSettingsRepositoryProvider);
        return kDemoMode ? DemoSettingsRepository(saved) : saved;
      }),
      if (!kDemoMode) ...[
        progressRepositoryProvider.overrideWith((ref) => ref.watch(driftProgressRepositoryProvider)),
        statsRepositoryProvider.overrideWith((ref) => ref.watch(driftStatsRepositoryProvider)),
        dailyRepositoryProvider.overrideWith((ref) => ref.watch(driftDailyRepositoryProvider.future)),
      ],
      entitlementRepositoryProvider.overrideWith((ref) => ref.watch(driftEntitlementRepositoryProvider)),
      purchaseServiceProvider.overrideWith((ref) {
        final store = ref.watch(sessionStoreProvider);
        final service = PurchaseServiceImpl(
          store: OpenIapStoreAdapter(),
          entitlements: ref.watch(entitlementRepositoryProvider),
          api: ref.watch(purchasesApiProvider),
          pending: PrefsPendingVerificationStore(prefs),
          analytics: ref.watch(analyticsProvider),
          hasSession: () => store.token != null,
          accountId: () => store.userId,
          errors: ref.watch(crashReporterProvider),
        );
        ref.onDispose(service.dispose);
        return service;
      }),
    ],
  );
  if (!kDemoMode) startBackgroundSync(container); // outbox → backend; never blocks

  // Guest sign-in + backend exchange, fire-and-forget.
  unawaited(
    container
        .read(sessionProvider.future)
        .then(
          (_) {},
          onError: (Object e, StackTrace st) {
            debugPrint('session: start-up sign-in failed: $e');
            // Offline is expected (the guest session retries); anything else is a bug.
            if (!(e is AuthException && e.kind == AuthErrorKind.network)) {
              crash.recordNonFatal(e, st, reason: 'startup_sign_in');
            }
          },
        ),
  );

  startPurchases(container); // store connect + reconcile in the background; entitlement → ad service

  PlatformBridge.start(container); // settings + lifecycle → audio/haptics; audio starts after first frame
  DiagnosticsBridge.start(container); // crash keys + the remaining analytics user properties

  // Ads: consent (UMP/ATT), SDK and preloads start after the first frame, never blocking start-up.
  if (!kDemoMode) {
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(container.read(adServiceProvider).init()));
  }

  runApp(UncontrolledProviderScope(container: container, child: const JadewellApp()));
}

/// Copy outside a widget tree (notifications), in the language on screen.
AppLocalizations _l10n(Ref ref) => lookupAppLocalizations(
  resolveAppLocale(ref.read(settingsProvider).value?.language, PlatformDispatcher.instance.locales),
);

({String title, String body}) _reminderTexts(AppLocalizations l, ReminderMessage message, int streak) {
  return switch (message) {
    ReminderMessage.streak => (title: l.reminderStreakTitle(streak), body: l.reminderStreakBody),
    ReminderMessage.daily => (title: l.reminderDailyTitle, body: l.reminderDailyBody),
    ReminderMessage.comeback => (title: l.reminderComebackTitle, body: l.reminderComebackBody),
  };
}

String? _nonEmpty(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
