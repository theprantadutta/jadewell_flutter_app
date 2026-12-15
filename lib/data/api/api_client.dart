import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../diagnostics/error_sink.dart';
import 'api_result.dart';
import 'install_identity.dart';

/// Thin HTTP client for the Jadewell API. Never blocks gameplay: callers get
/// an [ApiResult] and decide; nothing here retries (the sync engine does).
class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.identity,
    required this.tokenProvider,
    this.onUnauthorized,
    this.extraHeaders,
    this.errors = const NoOpErrorSink(),
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
  }) : _http = httpClient ?? http.Client();

  /// Includes the version prefix, e.g. `https://jadewell.pranta.dev/api/v1`.
  final String baseUrl;
  final InstallIdentity identity;

  /// Returns the current backend JWT, or null.
  final String? Function() tokenProvider;

  /// Called on any 401 so the session layer can re-mint the JWT.
  final void Function()? onUnauthorized;

  /// Headers read on every request (values that change while the app runs,
  /// e.g. `X-Reminders`), after [InstallIdentity.headers].
  final Map<String, String> Function()? extraHeaders;

  /// Gets a non-fatal for failures that point at a bug or an outage (5xx, an
  /// unparsable 2xx, an unknown error), never for offline, timeouts, 401 or
  /// validation answers, which are normal.
  final ErrorSink errors;
  final Duration timeout;
  final http.Client _http;

  Future<ApiResult<Map<String, dynamic>>> get(String path, {bool authenticated = true}) =>
      send('GET', path, authenticated: authenticated);

  Future<ApiResult<Map<String, dynamic>>> post(String path, {Object? body, bool authenticated = true}) =>
      send('POST', path, body: body, authenticated: authenticated);

  Future<ApiResult<Map<String, dynamic>>> patch(String path, {Object? body}) =>
      send('PATCH', path, body: body);

  Future<ApiResult<Map<String, dynamic>>> delete(String path) => send('DELETE', path);

  Future<ApiResult<Map<String, dynamic>>> send(
    String method,
    String path, {
    Object? body,
    bool authenticated = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final token = authenticated ? tokenProvider() : null;
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      ...identity.headers,
      ...?extraHeaders?.call(),
      if (token != null) 'Authorization': 'Bearer $token',
    };
    try {
      final request = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) request.body = jsonEncode(body);
      final streamed = await _http.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamed).timeout(timeout);
      final result = ApiFailureClassifier.decodeObject(response);
      if (result.failure == ApiFailure.unauthorized && authenticated) onUnauthorized?.call();
      if (result.failure == ApiFailure.serverUnavailable || result.failure == ApiFailure.badResponse) {
        errors.recordNonFatal(
          ApiCallException(method, path, result.failure!, result.statusCode),
          StackTrace.current,
          reason: 'api_${result.failure!.name}',
          keys: {'method': method, 'path': routeOf(path), 'status': result.statusCode ?? 0},
        );
      }
      return result;
    } on Object catch (e, st) {
      if (!_expected(e)) {
        errors.recordNonFatal(e, st, reason: 'api_unknown_error', keys: {'method': method, 'path': routeOf(path)});
      }
      return ApiResult.failed(ApiFailureClassifier.forError(e));
    }
  }

  /// Offline and slow networks are everyday conditions, not bugs.
  static bool _expected(Object e) =>
      e is TimeoutException || e is SocketException || e is http.ClientException || e is HandshakeException;

  /// [path] with ids replaced (`/friends/3f2a…` → `/friends/:id`) and the
  /// query dropped, so a non-fatal never carries an id and groups by route.
  static String routeOf(String path) => path
      .split('?')
      .first
      .split('/')
      .map((seg) => RegExp(r'^[0-9a-fA-F-]{8,}$|^\d+$').hasMatch(seg) || seg.contains('@') ? ':id' : seg)
      .join('/');

  void close() => _http.close();
}

/// A failed API call, as recorded for a non-fatal (no body, no ids).
class ApiCallException implements Exception {
  ApiCallException(this.method, String path, this.failure, this.statusCode) : route = ApiClient.routeOf(path);
  final String method;
  final String route;
  final ApiFailure failure;
  final int? statusCode;

  @override
  String toString() => 'ApiCallException($method $route: ${failure.name}, $statusCode)';
}
