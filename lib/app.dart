import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' as cupertino_ui show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_ui/material_ui.dart' as material_ui show GlobalMaterialLocalizations;

import 'data/models/settings.dart';
import 'state/data_providers.dart';
import 'state/platform_bridge.dart';
import 'state/push_controller.dart';
import 'state/reminder_controller.dart';
import 'state/reminder_policy.dart';
import 'state/store_listing_controller.dart';
import 'ui/demo/demo_driver.dart';
import 'ui/l10n/app_languages.dart';
import 'ui/l10n/generated/app_localizations.dart';
import 'ui/router.dart';
import 'ui/theme/jw_tablet_scale.dart';
import 'ui/theme/jw_theme.dart';
import 'ui/widgets/ad_tap_guard.dart';
import 'ui/widgets/jw_page_transitions.dart';
import 'ui/widgets/reduce_motion.dart';

/// Whether Home is the screen the player sees. The configuration's `uri` leaves
/// out pushed routes: with a board or Daily pushed over Home it is still /home.
@visibleForTesting
bool isHomeOnTop(RouteMatchList matches) => matches.lastOrNull?.matchedLocation == AppRoutes.home;

enum PushTapAction { open, wait, drop }

/// What a tapped push does, given the screen on top: wait for Home while the
/// app starts (splash, first tutorial), never leave a board, else open
/// [target] unless it is already there.
@visibleForTesting
PushTapAction pushTapAction(RouteMatchList matches, String target) {
  final top = matches.lastOrNull?.matchedLocation;
  if (top == null || top == AppRoutes.splash || top == AppRoutes.howToPlay) return PushTapAction.wait;
  if (top == target || top == AppRoutes.dailyPlay || top.startsWith('/game/') || top.startsWith('/cleared/')) {
    return PushTapAction.drop;
  }
  return PushTapAction.open;
}

/// Composition root widget: theme mode, reduce motion, text-scale clamp and router.
class JadewellApp extends ConsumerStatefulWidget {
  const JadewellApp({super.key});

  @override
  ConsumerState<JadewellApp> createState() => _JadewellAppState();
}

class _JadewellAppState extends ConsumerState<JadewellApp> {
  late final GoRouter _router = createAppRouter(observers: [ref.read(analyticsRouteObserverProvider)]);
  StreamSubscription<ReminderPayload>? _reminderTaps;
  StreamSubscription<String>? _pushOpens;

  /// Screen a tapped push asked for while the app was still starting.
  String? _pendingPush;

  @override
  void initState() {
    super.initState();
    // A reminder tapped while Jadewell was in the background: from Home, open
    // the daily board's screen; anywhere else (a board in play) stay put. A
    // cold launch from a reminder goes through the splash to Home as usual.
    _reminderTaps = ref.read(reminderControllerProvider).taps.listen((_) {
      if (isHomeOnTop(_router.routerDelegate.currentConfiguration)) {
        unawaited(_router.push(AppRoutes.daily));
      }
    });
    _pushOpens = ref.read(pushControllerProvider).opens.listen((route) {
      _pendingPush = switch (route) {
        'friends' => AppRoutes.friends,
        'daily' => AppRoutes.daily,
        _ => null,
      };
      _openPush();
    });
    _router.routerDelegate.addListener(_openPush);
  }

  void _openPush() {
    final target = _pendingPush;
    if (target == null) return;
    final action = ref.read(appUpdateProvider.notifier).updateRequired
        ? PushTapAction.drop
        : pushTapAction(_router.routerDelegate.currentConfiguration, target);
    if (action == PushTapAction.wait) return;
    _pendingPush = null;
    if (action == PushTapAction.open) {
      // Not while the router is still telling its listeners about Home.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_router.push(target));
      });
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  @override
  void dispose() {
    _reminderTaps?.cancel();
    _pushOpens?.cancel();
    _router.routerDelegate.removeListener(_openPush);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();
    return MaterialApp.router(
      routerConfig: _router,
      onGenerateTitle: (context) => AppLocalizations.of(context).appName,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: [
        AppLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        ...cupertino_ui.GlobalCupertinoLocalizations.delegates,
        ...material_ui.GlobalMaterialLocalizations.delegates,
      ],
      // Settings → Language; null follows the device, English when it has none of ours.
      locale: chosenLocale(settings.language),
      supportedLocales: AppLocalizations.supportedLocales,
      theme: buildJwThemeData(Brightness.light).copyWith(pageTransitionsTheme: JwPageTransitionsBuilder.theme),
      darkTheme: buildJwThemeData(Brightness.dark).copyWith(pageTransitionsTheme: JwPageTransitionsBuilder.theme),
      themeMode: switch (settings.theme) {
        ThemePreference.light => ThemeMode.light,
        ThemePreference.dark => ThemeMode.dark,
        ThemePreference.system => ThemeMode.system,
      },
      builder: (context, child) {
        // UI text follows the OS scale up to 130% (DESIGN_SYSTEM §3).
        final mq = MediaQuery.of(context);
        final content = MediaQuery(
          data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.3)),
          // A transparent Material above every route gives all text (splash,
          // custom-painted screens, overlays) a DefaultTextStyle, so nothing
          // falls back to the yellow-underlined "no Material" debug style.
          // Tablets lay out on a phone-tall, wider canvas and scale up.
          child: JwTabletScale(
            child: Material(
              type: MaterialType.transparency,
              child: JwReduceMotion(
                enabled: settings.reduceMotion,
                // Holds taps around full-screen ads on every screen, so the
                // tap that closes an App Open ad can't land on Home.
                child: AdTapGuard(child: kDemoMode ? DemoDriver(child: child!) : child!),
              ),
            ),
          ),
        );
        // Joined scripts (Arabic, Bengali, Hindi): the same theme without letter
        // spacing. The Theme is there for every language, so that switching
        // between scripts doesn't rebuild the whole app from scratch.
        final theme = Theme.of(context);
        return Theme(
          data: JwTheme.isCursive(Localizations.maybeLocaleOf(context))
              ? buildJwThemeData(
                  theme.brightness,
                  cursive: true,
                ).copyWith(pageTransitionsTheme: JwPageTransitionsBuilder.theme)
              : theme,
          child: content,
        );
      },
    );
  }
}
