import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/progress.dart';
import '../data/models/settings.dart';
import '../platform/analytics/analytics_service.dart';
import '../platform/crash/crash_reporter.dart';
import 'data_providers.dart';
import 'entitlement_providers.dart';
import 'platform_bridge.dart' show PlatformBridge;
import 'platform_providers.dart';
import 'reminder_controller.dart' show reminderPermissionProvider;
import 'session_controller.dart';

/// The daily reminder as the player has it: `on` (setting on and the OS
/// permits it), `off` (setting off, or notifications unsupported) or
/// `blocked` (setting on but no OS permission: refused, or not asked yet).
/// Null while loading. Analytics user property `reminders` and the API's
/// `X-Reminders` header.
final reminderStatusProvider = Provider.autoDispose<String?>((ref) {
  final settings = ref.watch(settingsProvider).value;
  if (settings == null) return null;
  if (!settings.dailyReminder || !ref.watch(notificationServiceProvider).isSupported) return 'off';
  final permitted = ref.watch(reminderPermissionProvider).value;
  if (permitted == null) return null;
  return permitted ? 'on' : 'blocked';
});

/// Analytics `streak_bucket`: the daily streak in coarse bands.
String streakBucket(int streak) => switch (streak) {
      <= 0 => '0',
      <= 2 => '1-2',
      <= 6 => '3-6',
      <= 29 => '7-29',
      _ => '30+',
    };

/// Analytics `clears_bucket`: boards cleared in coarse bands.
String clearsBucket(int clears) => switch (clears) {
      <= 0 => '0',
      <= 4 => '1-4',
      <= 19 => '5-19',
      <= 99 => '20-99',
      _ => '100+',
    };

/// Keeps crash keys and the analytics user properties that `PlatformBridge`
/// doesn't own up to date (docs/ANALYTICS.md):
///
/// * Crash keys `ads_removed`, `account`, `tile_size` (the game controller
///   sets the board keys, `BreadcrumbAnalytics` the route).
/// * User properties `reminders`, `streak_bucket`, `clears_bucket`, sent
///   only when the value changes.
///
/// Created once in main.dart; [dispose] stops it.
class DiagnosticsBridge {
  DiagnosticsBridge._(this._container);

  final ProviderContainer _container;
  final List<ProviderSubscription<Object?>> _subs = [];
  final Map<String, String?> _userProperties = {};

  static DiagnosticsBridge start(ProviderContainer container) => DiagnosticsBridge._(container).._attach();

  CrashReporter get _crash => _container.read(crashReporterProvider);

  void _attach() {
    _subs
      ..add(_container.listen<Entitlement>(entitlementProvider, (_, next) {
        _crash
          ..setKey(CrashKeys.adsRemoved, next.adsRemoved)
          ..setKey(CrashKeys.plus, next.plus);
      }, fireImmediately: true))
      ..add(_container.listen<AsyncValue<BackendSession>>(sessionProvider, (_, next) {
        final identity = next.value?.identity;
        if (identity != null) _crash.setKey(CrashKeys.account, PlatformBridge.accountKind(identity.providers));
      }, fireImmediately: true))
      ..add(_container.listen<AsyncValue<AppSettings>>(settingsProvider, (_, next) {
        final s = next.value;
        if (s != null) _crash.setKey(CrashKeys.tileSize, s.tileSize.name);
      }, fireImmediately: true))
      ..add(_container.listen<String?>(reminderStatusProvider, (_, next) {
        if (next != null) _setUserProperty(AnalyticsUserProperties.reminders, next);
      }, fireImmediately: true))
      ..add(_container.listen<AsyncValue<PlayerStats>>(statsProvider, (_, next) {
        final stats = next.value;
        if (stats != null) _setUserProperty(AnalyticsUserProperties.clearsBucket, clearsBucket(stats.boardsCleared));
      }, fireImmediately: true))
      ..add(_container.listen<AsyncValue<DailyStatus>>(dailyProvider, (_, next) {
        final daily = next.value;
        if (daily != null) _setUserProperty(AnalyticsUserProperties.streakBucket, streakBucket(daily.streak));
      }, fireImmediately: true));
  }

  void _setUserProperty(String name, String? value) {
    if (_userProperties.containsKey(name) && _userProperties[name] == value) return;
    _userProperties[name] = value;
    unawaited(_container.read(analyticsProvider).setUserProperty(name, value));
  }

  void dispose() {
    for (final s in _subs) {
      s.close();
    }
    _subs.clear();
  }
}
