import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/platform/crash/breadcrumb_analytics.dart';
import 'package:jadewell_flutter_app/platform/crash/crash_reporter.dart';

class _Crash implements CrashReporter {
  final logs = <String>[];
  final keys = <String, Object>{};
  @override
  void recordNonFatal(Object error, StackTrace? stack, {required String reason, Map<String, Object>? keys}) {}
  @override
  void log(String message) => logs.add(message);
  @override
  void setKey(String key, Object value) => keys[key] = value;
  @override
  void setUserId(String id) {}
}

class _Analytics implements AnalyticsService {
  final events = <String>[];
  final screens = <String>[];
  @override
  Future<void> log(String event, [Map<String, Object> params = const {}]) async => events.add(event);
  @override
  Future<void> screen(String name) async => screens.add(name);
  @override
  Future<void> setUserProperty(String name, String? value) async {}
}

void main() {
  test('NonFatalBudget allows a few per reason per session', () {
    final b = NonFatalBudget(perReason: 2);
    expect([b.take('a'), b.take('a'), b.take('a'), b.take('b')], [true, true, false, true]);
  });

  test('BreadcrumbAnalytics: events become breadcrumbs, screens set the route key', () async {
    final crash = _Crash();
    final inner = _Analytics();
    final a = BreadcrumbAnalytics(inner, crash);
    await a.log(AnalyticsEvents.boardAbandon, {'layout_id': 'turtle', 'trigger': 'quit', 'time_ms': 1234});
    await a.screen('legal_privacy');
    expect(inner.events, [AnalyticsEvents.boardAbandon]);
    expect(inner.screens, ['legal_privacy']);
    expect(crash.logs, ['board_abandon layout_id=turtle trigger=quit', 'screen legal_privacy']);
    expect(crash.keys, {CrashKeys.route: 'legal_privacy'});
  });
}
