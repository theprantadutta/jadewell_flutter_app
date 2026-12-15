import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import 'crash_reporter.dart';

/// Crashlytics, release builds only (docs/ARCHITECTURE.md §0 and §6).
///
/// Collection is switched off in debug and profile, so developer machines
/// never reach the production dashboard, and the error hooks are only
/// installed in release: debug keeps Flutter's red screen and console dump.
/// Call after `Firebase.initializeApp`. Returns whether reporting is live
/// (release, and collection could be switched on).
Future<bool> installCrashReporting() async {
  final crashlytics = FirebaseCrashlytics.instance;
  try {
    await crashlytics.setCrashlyticsCollectionEnabled(kReleaseMode);
  } catch (e) {
    debugPrint('crash: setCrashlyticsCollectionEnabled failed: $e');
    return false;
  }
  if (!kReleaseMode) return false;

  // Framework errors (build/layout/paint, gesture callbacks): fatal.
  FlutterError.onError = crashlytics.recordFlutterFatalError;

  // Everything else that escapes to the root zone (async errors, platform
  // channel callbacks). The app keeps running, so these are non-fatal.
  // Returning true marks the error as handled.
  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(crashlytics.recordError(error, stack, reason: 'uncaught_async', fatal: false));
    return true;
  };
  return true;
}

/// [CrashReporter] on Crashlytics (release builds; main.dart picks it).
/// Non-fatals are rate-limited per reason per session ([NonFatalBudget]);
/// their [keys] go into the report's log lines, not the global custom keys.
class CrashlyticsReporter implements CrashReporter {
  CrashlyticsReporter([FirebaseCrashlytics? crashlytics, NonFatalBudget? budget])
      : _crashlytics = crashlytics ?? FirebaseCrashlytics.instance,
        _budget = budget ?? NonFatalBudget();

  final FirebaseCrashlytics _crashlytics;
  final NonFatalBudget _budget;
  final Map<String, Object> _keys = {};

  static const _maxLog = 200;

  @override
  void recordNonFatal(Object error, StackTrace? stack, {required String reason, Map<String, Object>? keys}) {
    if (!_budget.take(reason)) return;
    unawaited(_guard(_crashlytics.recordError(
      error,
      stack,
      reason: reason,
      information: [for (final e in (keys ?? const <String, Object>{}).entries) '${e.key}=${e.value}'],
      fatal: false,
    )));
  }

  @override
  void log(String message) =>
      unawaited(_guard(_crashlytics.log(message.length > _maxLog ? message.substring(0, _maxLog) : message)));

  @override
  void setKey(String key, Object value) {
    if (_keys[key] == value) return;
    _keys[key] = value;
    unawaited(_guard(_crashlytics.setCustomKey(key, value)));
  }

  @override
  void setUserId(String id) => unawaited(_guard(_crashlytics.setUserIdentifier(id)));

  static Future<void> _guard(Future<void> f) async {
    try {
      await f;
    } catch (e) {
      debugPrint('crash: Crashlytics call failed: $e');
    }
  }
}
