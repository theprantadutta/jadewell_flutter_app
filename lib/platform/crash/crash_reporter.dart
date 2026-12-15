import 'package:flutter/foundation.dart' show debugPrint;

import '../../data/diagnostics/error_sink.dart';

export '../../data/diagnostics/error_sink.dart';

/// Crash reporting behind an interface (docs/ANALYTICS.md "Crashlytics").
/// Implementations: no-op (tests, default), debug-print (debug/profile) and
/// Crashlytics (release only, `crashlytics_impl.dart`), swapped via
/// `crashReporterProvider`.
abstract interface class CrashReporter implements ErrorSink {
  /// A custom key shown on every later crash and non-fatal (String, int,
  /// double or bool). Implementations skip a value that has not changed.
  void setKey(String key, Object value);

  /// The anonymous install id (never an e-mail, user name or Firebase uid).
  void setUserId(String id);
}

/// Custom key names in one place (Crashlytics → Keys).
abstract final class CrashKeys {
  static const route = 'route'; // screen name, as in analytics screen_view
  static const layoutId = 'layout_id';
  static const daily = 'daily'; // bool
  static const tilesLeft = 'tiles_left';
  static const lifetimeClears = 'lifetime_clears';
  static const adsRemoved = 'ads_removed'; // bool: Remove ads or Plus
  static const plus = 'plus'; // bool
  static const account = 'account'; // guest, google, apple, other
  static const locale = 'locale'; // device locale, e.g. en_US
  static const tileSize = 'tile_size'; // small, medium, large
}

class NoOpCrashReporter implements CrashReporter {
  const NoOpCrashReporter();
  @override
  void recordNonFatal(Object error, StackTrace? stack, {required String reason, Map<String, Object>? keys}) {}
  @override
  void log(String message) {}
  @override
  void setKey(String key, Object value) {}
  @override
  void setUserId(String id) {}
}

/// Per-session budget of non-fatals per reason, so a failure in a loop (a
/// retry, a stream that keeps erroring) can't flood the dashboard.
class NonFatalBudget {
  NonFatalBudget({this.perReason = 3});

  final int perReason;
  final Map<String, int> _used = {};

  /// Whether one more non-fatal with [reason] may be sent (and counts it).
  bool take(String reason) {
    final n = _used[reason] ?? 0;
    if (n >= perReason) return false;
    _used[reason] = n + 1;
    return true;
  }
}

/// Debug and profile builds: prints what release would send (`crash: ...`).
class DebugPrintCrashReporter implements CrashReporter {
  DebugPrintCrashReporter({NonFatalBudget? budget}) : _budget = budget ?? NonFatalBudget();

  final NonFatalBudget _budget;
  final Map<String, Object> _keys = {};

  @override
  void recordNonFatal(Object error, StackTrace? stack, {required String reason, Map<String, Object>? keys}) {
    if (!_budget.take(reason)) return;
    debugPrint('crash: non-fatal [$reason] $error${keys == null || keys.isEmpty ? '' : ' $keys'}');
  }

  /// Not printed: most breadcrumbs mirror analytics events, which already print.
  @override
  void log(String message) {}

  @override
  void setKey(String key, Object value) {
    if (_keys[key] == value) return;
    _keys[key] = value;
    debugPrint('crash: key $key=$value');
  }

  @override
  void setUserId(String id) => debugPrint('crash: user id set');
}
