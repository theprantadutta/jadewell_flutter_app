import 'dart:async';

import 'package:flutter/widgets.dart';

import 'analytics_service.dart';

/// Logs a screen view whenever the visible route changes. Attach it to the
/// router (`GoRouter(observers: [AnalyticsRouteObserver(analytics)])`); it
/// reads `Route.settings.name`, which go_router fills from `GoRoute.name`
/// (falling back to the path), plus a path parameter for [detailParams]
/// routes. Popups and unnamed routes are skipped, and the same screen is not
/// logged twice in a row.
class AnalyticsRouteObserver extends NavigatorObserver {
  AnalyticsRouteObserver(this._analytics, {String? Function(Route<dynamic> route)? nameOf})
      : _nameOf = nameOf ?? _defaultName;

  final AnalyticsService _analytics;
  final String? Function(Route<dynamic> route) _nameOf;
  String? _last;

  /// Routes whose screen name carries a path parameter, so one route with
  /// several documents reports which one: `legal` → `legal_privacy`.
  static const detailParams = {'legal': 'doc'};

  static String? _defaultName(Route<dynamic> route) {
    if (route is! PageRoute) return null;
    final name = route.settings.name;
    final param = detailParams[name];
    final args = route.settings.arguments;
    if (param != null && args is Map && args[param] is String && (args[param] as String).isNotEmpty) {
      return '${name}_${args[param]}';
    }
    return name;
  }

  void _track(Route<dynamic>? route) {
    if (route == null) return;
    final name = _nameOf(route);
    if (name == null || name.isEmpty || name == _last) return;
    _last = name;
    unawaited(_analytics.screen(name));
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _track(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _track(previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _track(newRoute);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _track(previousRoute);
}
