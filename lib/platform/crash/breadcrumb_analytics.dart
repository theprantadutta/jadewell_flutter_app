import '../analytics/analytics_service.dart';
import 'crash_reporter.dart';

/// Wraps the analytics service so every event is also a crash breadcrumb and
/// every screen view sets the `route` crash key. A crash then shows the
/// game, purchase and ad lifecycle that led to it (board loaded, ad shown,
/// purchase started, ...) without a second set of log calls.
///
/// Breadcrumbs carry the event name and a few short, non-PII params only
/// ([breadcrumbParams]).
class BreadcrumbAnalytics implements AnalyticsService {
  BreadcrumbAnalytics(this._inner, this._crash);

  final AnalyticsService _inner;
  final CrashReporter _crash;

  /// Params copied into the breadcrumb (all short enums or ids).
  static const breadcrumbParams = {
    'layout_id', 'daily', 'trigger', 'kind', 'result', 'format', 'placement', 'reason', 'code', 'choice', 'tiles_left',
  };

  static String breadcrumb(String event, Map<String, Object> params) {
    final b = StringBuffer(event);
    for (final e in params.entries) {
      if (breadcrumbParams.contains(e.key)) b.write(' ${e.key}=${e.value}');
    }
    return b.toString();
  }

  @override
  Future<void> log(String event, [Map<String, Object> params = const {}]) {
    _crash.log(breadcrumb(event, params));
    return _inner.log(event, params);
  }

  @override
  Future<void> screen(String name) {
    _crash.setKey(CrashKeys.route, name);
    _crash.log('screen $name');
    return _inner.screen(name);
  }

  @override
  Future<void> setUserProperty(String name, String? value) => _inner.setUserProperty(name, value);
}
