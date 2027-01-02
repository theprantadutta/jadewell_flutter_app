import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../data/models/settings.dart';
import '../../../platform/analytics/analytics_service.dart';
import '../../../platform/store_listing/store_listing_service.dart';
import '../../../state/cross_promo_providers.dart';
import '../../../state/data_providers.dart';
import '../../../state/entitlement_providers.dart';
import '../../../state/platform_providers.dart';
import '../../../state/push_controller.dart';
import '../../../state/refresh_rate_controller.dart';
import '../../../state/reminder_controller.dart';
import '../../../state/session_controller.dart';
import '../../../state/social_providers.dart';
import '../../../state/store_listing_controller.dart';
import '../../l10n/app_languages.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/widgets.dart';
import '../legal/legal_screen.dart';
import '../reminder/reminder_primer_sheet.dart';
import 'refresh_rate_dialog.dart';
import 'screen_chrome.dart';

/// Settings: feedback, display, notifications, account, support and legal. Every change
/// persists through [SettingsController.change] and logs `settings_changed`
/// with the setting's name only.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(settingsProvider).value ?? const AppSettings();
    final session = ref.watch(sessionProvider).value;
    // The entitlement is the truth; the ad service's flag mirrors it.
    final owned = ref.watch(entitlementProvider);
    final adsRemoved = owned.adsRemoved || ref.watch(adServiceProvider).adsRemoved;
    // The cheapest product still to buy (Plus once Remove ads is owned);
    // null while the store sells nothing more.
    final offerPrice = ref.watch(lowestOfferPriceProvider);
    final String? rowValue;
    if (owned.plus) {
      rowValue = l.storePurchased;
    } else if (owned.adsRemoved) {
      rowValue = offerPrice ?? l.storePurchased; // the Plus upgrade, when on sale
    } else if (adsRemoved) {
      rowValue = l.storePurchased; // the ad service says ads are off (demo builds)
    } else {
      rowValue = offerPrice;
    }
    final ads = ref.watch(adServiceProvider);
    final version = ref.watch(appVersionProvider).value;
    final display = ref.watch(displayServiceProvider);
    final refresh = ref.watch(refreshRateProvider);
    final store = ref.watch(storeListingProvider);
    final haptic = ref.watch(hapticsProvider).selection;
    final notifications = ref.watch(notificationServiceProvider);
    final reminderPermitted = ref.watch(reminderPermissionProvider).value ?? false;
    final push = ref.watch(pushSwitchesProvider);
    final hasMoreGames = ref.watch(promotedGamesProvider).isNotEmpty;

    // `setting_value`: the new choice (enum name, or 1/0 for a switch); never PII.
    void change(String name, Object value, AppSettings Function(AppSettings) edit) {
      unawaited(ref.read(settingsProvider.notifier).change(edit));
      unawaited(
        ref.read(analyticsProvider).log(AnalyticsEvents.settingsChanged, {'setting': name, 'setting_value': value}),
      );
    }

    Widget toggle(String label, bool value, ValueChanged<bool> onChanged) =>
        JwToggle(value: value, onChanged: onChanged, onHaptic: haptic, semanticLabel: label);

    final identity = session?.identity;
    final accountValue = switch (identity) {
      null => l.accountGuest,
      final i when i.isAnonymous => l.accountGuest,
      final i when i.providers.contains('google.com') => l.accountProviderGoogle,
      final i when i.providers.contains('apple.com') => l.accountProviderApple,
      final i => i.email ?? l.accountProviderEmail,
    };

    final side = JwPage.listSide(context);
    return JwPage(
      title: l.settingsTitle,
      onHaptic: haptic,
      trailing: JwIconButton(
        icon: JwIcons.user,
        semanticLabel: l.settingsAccount,
        onHaptic: haptic,
        onPressed: () => context.push(AppRoutes.account),
      ),
      child: ListView(
        padding: EdgeInsets.fromLTRB(side, 4, side, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          JwSectionTitle(l.settingsGroupFeedback, top: 16),
          JwListGroup(
            children: [
              JwListRow(
                icon: JwIcons.music,
                title: l.settingsMusic,
                trailing: toggle(l.settingsMusic, s.music, (v) {
                  ref.read(audioProvider).setMusicEnabled(v);
                  change('music', v ? 1 : 0, (x) => x.copyWith(music: v));
                }),
              ),
              JwListRow(
                icon: JwIcons.sound,
                title: l.settingsSoundEffects,
                trailing: toggle(l.settingsSoundEffects, s.soundEffects, (v) {
                  ref.read(audioProvider).setSfxEnabled(v);
                  change('sound_effects', v ? 1 : 0, (x) => x.copyWith(soundEffects: v));
                }),
              ),
              JwListRow(
                icon: JwIcons.vib,
                title: l.settingsHaptics,
                trailing: toggle(l.settingsHaptics, s.haptics, (v) {
                  ref.read(hapticsProvider).setEnabled(v);
                  change('haptics', v ? 1 : 0, (x) => x.copyWith(haptics: v));
                }),
              ),
            ],
          ),
          JwSectionTitle(l.settingsGroupDisplay),
          JwListGroup(
            children: [
              JwListRow(
                key: const ValueKey('settings-language'),
                icon: JwIcons.globe,
                title: l.settingsLanguage,
                // The language on screen, also while it follows the device.
                value: appLanguages[l.localeName],
                chevron: true,
                onHaptic: haptic,
                onTap: () => context.push(AppRoutes.language),
              ),
              JwListRow(
                icon: JwIcons.sun,
                title: l.settingsTheme,
                below: JwSegmented<ThemePreference>(
                  inset: true,
                  segments: {
                    ThemePreference.light: l.settingsThemeLight,
                    ThemePreference.dark: l.settingsThemeDark,
                    ThemePreference.system: l.settingsThemeSystem,
                  },
                  selected: s.theme,
                  onHaptic: haptic,
                  onChanged: (v) => change('theme', v.name, (x) => x.copyWith(theme: v)),
                ),
              ),
              JwListRow(
                icon: JwIcons.clock,
                title: l.settingsShowTimer,
                trailing: toggle(
                  l.settingsShowTimer,
                  s.showTimer,
                  (v) => change('show_timer', v ? 1 : 0, (x) => x.copyWith(showTimer: v)),
                ),
              ),
              JwListRow(
                icon: JwIcons.tile,
                title: l.settingsTileSize,
                value: _tileSizeLabel(l, s.tileSize),
                chevron: true,
                onHaptic: haptic,
                onTap: () async {
                  final picked = await _pickTileSize(context, s.tileSize, haptic);
                  if (picked != null && picked != s.tileSize && context.mounted) {
                    change('tile_size', picked.name, (x) => x.copyWith(tileSize: picked));
                  }
                },
              ),
              // Android only (iOS keeps its own cadence), and only on a
              // screen with a choice of rates.
              if (display.canControl && (refresh.rates?.canChoose ?? false))
                JwListRow(
                  key: const ValueKey('settings-refresh-rate'),
                  icon: JwIcons.gauge,
                  title: l.settingsRefreshRate,
                  subtitle: refreshRateSummary(l, refresh),
                  value: refresh.rates!.current > 0 ? l.settingsRefreshHz('${refresh.rates!.current.round()}') : null,
                  chevron: true,
                  onHaptic: haptic,
                  onTap: () => showRefreshRateDialog(context),
                ),
              JwListRow(
                icon: JwIcons.motion,
                title: l.settingsReduceMotion,
                trailing: toggle(
                  l.settingsReduceMotion,
                  s.reduceMotion,
                  (v) => change('reduce_motion', v ? 1 : 0, (x) => x.copyWith(reduceMotion: v)),
                ),
              ),
            ],
          ),
          if (notifications.isSupported) ...[
            JwSectionTitle(l.settingsGroupNotifications),
            // On only when the setting and the OS permission both are.
            // Switching it on without the permission opens the primer
            // first; only "Turn on reminders" asks the OS, "Not now"
            // leaves it off. Once the OS said no, it asks the OS directly
            // and points to the phone's settings.
            JwListGroup(
              children: [
                JwListRow(
                  icon: JwIcons.clock,
                  title: l.settingsDailyReminder,
                  trailing: toggle(l.settingsDailyReminder, s.dailyReminder && reminderPermitted, (v) async {
                    // Logged once the outcome is known: `setting_value` is whether
                    // reminders ended up on (a refused OS dialog leaves 0).
                    final analytics = ref.read(analyticsProvider);
                    void logged(bool on) => unawaited(
                      analytics.log(AnalyticsEvents.settingsChanged, {
                        'setting': 'daily_reminder',
                        'setting_value': on ? 1 : 0,
                      }),
                    );
                    final reminders = ref.read(reminderControllerProvider);
                    // `ref` is gone if the player leaves before the OS answers.
                    final container = ProviderScope.containerOf(context, listen: false);
                    if (v && await reminders.settingsNeedsPrimer()) {
                      if (!context.mounted) return;
                      final yes = await showReminderPrimer(context);
                      final result = await reminders.answerPrompt(accepted: yes, source: ReminderPromptSource.settings);
                      logged(result == ReminderPromptResult.accepted);
                      container.invalidate(reminderPermissionProvider);
                      if (result == ReminderPromptResult.osDenied && context.mounted) {
                        showJwToast(context, l.settingsDailyReminderBlocked);
                      }
                      return;
                    }
                    final on = await reminders.setEnabled(v);
                    logged(v && on);
                    container.invalidate(reminderPermissionProvider);
                    if (v && !on && context.mounted) showJwToast(context, l.settingsDailyReminderBlocked);
                  }),
                  subtitle: l.settingsDailyReminderHint,
                ),
                for (final (key, icon, title, hint, on) in [
                  ('push_friends', JwIcons.heart, l.settingsFriends, l.settingsPushFriendsHint, push.friends),
                  ('push_news', JwIcons.sparkle, l.settingsPushNews, l.settingsPushNewsHint, push.news),
                ])
                  if (ref.watch(pushServiceProvider).isSupported)
                    JwListRow(
                      key: ValueKey('settings-$key'),
                      icon: icon,
                      title: title,
                      subtitle: hint,
                      trailing: toggle(title, on && reminderPermitted, (v) => _setPush(context, ref, key, v)),
                    ),
              ],
            ),
          ],
          JwSectionTitle(l.settingsGroupAccount),
          JwListGroup(
            children: [
              JwListRow(
                icon: JwIcons.user,
                title: l.settingsAccount,
                value: accountValue,
                chevron: true,
                onHaptic: haptic,
                onTap: () => context.push(AppRoutes.account),
              ),
              JwListRow(
                icon: JwIcons.heart,
                title: l.settingsFriends,
                chevron: true,
                onHaptic: haptic,
                onTap: () => context.push(AppRoutes.friends),
              ),
              JwListRow(
                icon: JwIcons.bag,
                title: l.settingsRemoveAds,
                value: rowValue,
                chevron: true,
                onHaptic: haptic,
                onTap: () => context.push(AppRoutes.storeFrom('settings')),
              ),
              JwListRow(
                icon: JwIcons.trash,
                title: l.settingsResetProgress,
                destructive: true,
                onHaptic: haptic,
                onTap: () => _confirmReset(context, ref),
              ),
            ],
          ),
          JwSectionTitle(l.settingsGroupSupport),
          JwListGroup(
            children: [
              JwListRow(
                key: const ValueKey('settings-how-to-play'),
                icon: JwIcons.info,
                title: l.settingsHowToPlay,
                chevron: true,
                onHaptic: haptic,
                onTap: () => context.push(AppRoutes.howToPlay),
              ),
              JwListRow(
                icon: JwIcons.mail,
                title: l.settingsContactUs,
                chevron: true,
                onHaptic: haptic,
                onTap: () => openContactEmail(context, version: version),
              ),
              if (store.canOpenStoreListing)
                JwListRow(
                  icon: JwIcons.star,
                  title: l.settingsRateApp,
                  chevron: true,
                  onHaptic: haptic,
                  onTap: () async {
                    final analytics = ref.read(analyticsProvider);
                    final ok = await store.openStoreListing();
                    unawaited(analytics.log(AnalyticsEvents.rateTap, {'result': ok ? 'opened' : 'failed'}));
                    if (!ok && context.mounted) showJwToast(context, l.settingsRateAppFailed);
                  },
                ),
              if (store.shareLink case final link?)
                JwListRow(
                  key: const ValueKey('settings-share-app'),
                  icon: JwIcons.share,
                  title: l.settingsShareApp,
                  chevron: true,
                  onHaptic: haptic,
                  onTap: () => _shareApp(context, ref, link),
                ),
              JwListRow(
                key: const ValueKey('settings-developer'),
                icon: JwIcons.heart,
                title: l.settingsDeveloper,
                chevron: true,
                onHaptic: haptic,
                onTap: () => context.push(AppRoutes.developer, extra: version),
              ),
              // The owner's other games (docs/CROSS_PROMO.md). Only ever
              // opened from here, by the player's tap; hidden where no game
              // has a listing on this platform's store (web, desktop).
              if (hasMoreGames)
                JwListRow(
                  key: const ValueKey('settings-more-games'),
                  icon: JwIcons.play,
                  title: l.settingsMoreGames,
                  chevron: true,
                  onHaptic: haptic,
                  onTap: () => context.push(AppRoutes.moreGamesFrom('settings')),
                ),
              if (store.releasePlatform != null) _UpdatesRow(onHaptic: haptic),
            ],
          ),
          JwSectionTitle(l.settingsGroupLegal),
          JwListGroup(
            children: [
              JwListRow(
                icon: JwIcons.shield,
                title: l.legalPrivacy,
                chevron: true,
                onHaptic: haptic,
                onTap: () => context.push(AppRoutes.legal(LegalDoc.privacy)),
              ),
              JwListRow(
                icon: JwIcons.text,
                title: l.legalTerms,
                chevron: true,
                onHaptic: haptic,
                onTap: () => context.push(AppRoutes.legal(LegalDoc.terms)),
              ),
              JwListRow(
                icon: JwIcons.bag,
                title: l.legalRefund,
                chevron: true,
                onHaptic: haptic,
                onTap: () => context.push(AppRoutes.legal(LegalDoc.refund)),
              ),
              // UMP decides whether a privacy options entry point is required
              // (e.g. EEA/UK); elsewhere the row would open nothing.
              if (ads.privacyOptionsRequired)
                JwListRow(
                  icon: JwIcons.eye,
                  title: l.settingsAdPrivacy,
                  chevron: true,
                  onHaptic: haptic,
                  onTap: () async {
                    final ok = await ads.showPrivacyOptions();
                    if (!ok && context.mounted) showJwToast(context, l.settingsAdPrivacyFailed);
                  },
                ),
            ],
          ),
          const SizedBox(height: 26),
          _Footer(version: version),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// Friends / News. Without the OS permission every switch shows off; a yes
  /// to the OS then turns on only the one that was tapped.
  Future<void> _setPush(BuildContext context, WidgetRef ref, String key, bool on) async {
    final l = AppLocalizations.of(context);
    final friends = key == 'push_friends';
    final container = ProviderScope.containerOf(context, listen: false);
    final notifications = container.read(notificationServiceProvider);
    final switches = container.read(pushSwitchesProvider.notifier);
    var granted = true;
    if (on && !await notifications.hasPermission()) {
      granted = await notifications.requestPermission();
      if (granted) {
        switches.set(friends: friends, news: !friends);
        await container.read(settingsProvider.notifier).change((s) => s.copyWith(dailyReminder: false));
      }
      container.invalidate(reminderPermissionProvider);
    }
    if (granted) friends ? switches.set(friends: on) : switches.set(news: on);
    unawaited(
      container.read(analyticsProvider).log(AnalyticsEvents.settingsChanged, {
        'setting': key,
        'setting_value': on && granted ? 1 : 0,
      }),
    );
    if (!granted && context.mounted) showJwToast(context, l.settingsDailyReminderBlocked);
  }

  static String _tileSizeLabel(AppLocalizations l, TileSizePreference t) => switch (t) {
    TileSizePreference.small => l.settingsTileSizeSmall,
    TileSizePreference.medium => l.settingsTileSizeMedium,
    TileSizePreference.large => l.settingsTileSizeLarge,
  };

  Future<TileSizePreference?> _pickTileSize(BuildContext context, TileSizePreference current, VoidCallback haptic) {
    final l = AppLocalizations.of(context);
    return showJwModal<TileSizePreference>(
      context,
      builder: (ctx) => JwDialog(
        leading: const JwDisc(icon: JwIcons.tile),
        title: l.settingsTileSize,
        body: l.settingsTileSizeHint,
        child: JwListGroup(
          children: [
            for (final t in TileSizePreference.values)
              JwListRow(
                title: _tileSizeLabel(l, t),
                semanticLabel: _tileSizeLabel(l, t),
                trailing: t == current ? JwIcon(JwIcons.check, size: 20, color: ctx.jw.accent) : null,
                onHaptic: haptic,
                onTap: () => Navigator.of(ctx).pop(t),
              ),
          ],
        ),
      ),
    );
  }

  /// System share sheet with the store link. Falls back to the clipboard when
  /// the platform has no share sheet.
  Future<void> _shareApp(BuildContext context, WidgetRef ref, Uri link) async {
    final l = AppLocalizations.of(context);
    final text = l.settingsShareAppText(link.toString());
    final analytics = ref.read(analyticsProvider);
    // iPad anchors the share popover to a rect; the screen centre will do.
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    String result;
    try {
      final shared = await SharePlus.instance.share(ShareParams(text: text, sharePositionOrigin: origin));
      result = shareResultName(shared.status);
    } on Object {
      await Clipboard.setData(ClipboardData(text: text));
      result = 'copied';
      if (context.mounted) showJwToast(context, l.settingsShareAppCopied);
    }
    unawaited(analytics.log(AnalyticsEvents.appShared, {'source': 'settings', 'result': result}));
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final progress = ref.read(progressRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final ok = await showJwConfirm(
      context,
      title: l.resetTitle,
      body: l.resetBody,
      confirmLabel: l.resetConfirm,
      cancelLabel: l.commonCancel,
      destructive: true,
    );
    if (!ok) return;
    await progress.resetAll();
    unawaited(analytics.log(AnalyticsEvents.settingsChanged, {'setting': 'reset_progress'}));
    if (!context.mounted) return;
    showJwToast(context, l.resetDone);
    // A board paused under Settings was reset too: don't return to it.
    context.go(AppRoutes.home);
  }
}

/// App updates: a spinner while Play is asked, then what came of it.
class _UpdatesRow extends ConsumerStatefulWidget {
  const _UpdatesRow({required this.onHaptic});

  final VoidCallback onHaptic;

  @override
  ConsumerState<_UpdatesRow> createState() => _UpdatesRowState();
}

class _UpdatesRowState extends ConsumerState<_UpdatesRow> {
  /// How long a restart into a downloaded update may take. Play's plugin never
  /// answers that call, so still being here afterwards means it failed.
  static const _restartTimeout = Duration(seconds: 12);

  bool _busy = false;

  Future<void> _check() async {
    if (_busy) return;
    setState(() => _busy = true);
    final running = ref.read(appUpdateProvider.notifier).checkFromSettings();
    ManualUpdateResult? result;
    while (result == null) {
      try {
        result = await running.timeout(_restartTimeout);
      } on TimeoutException {
        if (!mounted) return;
        // Play's own update screen may stay open for minutes: keep waiting.
        if (ref.read(appUpdateProvider) == UpdateState.downloaded) result = ManualUpdateResult.started;
      } on Object {
        result = ManualUpdateResult.unavailable;
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    final l = AppLocalizations.of(context);
    final msg = switch (result) {
      ManualUpdateResult.upToDate => l.settingsUpdateLatestToast,
      ManualUpdateResult.unavailable =>
        ref.read(storeListingProvider).supportsUpdates
            ? l.settingsUpdateUnavailableToast
            : l.settingsUpdateCheckFailedToast,
      ManualUpdateResult.storeFailed => l.updateStoreFailed,
      ManualUpdateResult.started => switch (ref.read(appUpdateProvider)) {
        UpdateState.downloading => l.settingsUpdateDownloadingToast,
        // The restart didn't happen.
        UpdateState.downloaded => l.settingsUpdateInstallFailedToast,
        _ => null,
      },
      ManualUpdateResult.declined => null,
    };
    if (msg != null) showJwToast(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return JwListRow(
      key: const ValueKey('settings-updates'),
      icon: JwIcons.download,
      title: l.settingsUpdates,
      value: switch (ref.watch(appUpdateProvider)) {
        UpdateState.unknown => null,
        UpdateState.upToDate => l.settingsUpdateUpToDate,
        UpdateState.available => l.settingsUpdateAvailable,
        UpdateState.downloading => l.settingsUpdateDownloading,
        UpdateState.downloaded => l.settingsUpdateReady,
      },
      chevron: !_busy,
      trailing: _busy ? const JwSpinner() : null,
      onHaptic: widget.onHaptic,
      onTap: _busy ? null : _check,
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.version});

  final String? version;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final muted = jw.text.callout.copyWith(color: jw.textMuted);
    final version = this.version;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '${l.appName} '),
          if (version != null) TextSpan(text: version),
        ],
      ),
      style: muted,
      textAlign: TextAlign.center,
    );
  }
}

/// `app_shared.result` for the share sheet's outcome. Android reports
/// `unavailable` for most targets (it can't tell), so read `shared` as a
/// floor, not a total.
String shareResultName(ShareResultStatus status) => switch (status) {
  ShareResultStatus.success => 'shared',
  ShareResultStatus.dismissed => 'dismissed',
  ShareResultStatus.unavailable => 'unavailable',
};
