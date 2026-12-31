import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jadewell_flutter_app/data/api/api_client.dart';
import 'package:jadewell_flutter_app/data/api/api_result.dart';
import 'package:jadewell_flutter_app/data/api/install_identity.dart';
import 'package:jadewell_flutter_app/data/diagnostics/error_sink.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Errors implements ErrorSink {
  final reasons = <String>[];
  final keys = <Map<String, Object>?>[];
  @override
  void recordNonFatal(Object error, StackTrace? stack, {required String reason, Map<String, Object>? keys}) {
    reasons.add(reason);
    this.keys.add(keys);
  }

  @override
  void log(String message) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late InstallIdentity identity;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Jadewell',
      packageName: 'com.pranta.jadewell',
      version: '1.0.9',
      buildNumber: '11',
      buildSignature: '',
    );
    identity = await InstallIdentity.load();
  });

  ApiClient client(MockClientHandler handler, {_Errors? errors, Map<String, String> Function()? extra}) => ApiClient(
        baseUrl: 'https://api.test/api/v1',
        identity: identity,
        tokenProvider: () => 'jwt',
        httpClient: MockClient(handler),
        extraHeaders: extra,
        errors: errors ?? _Errors(),
      );

  test('install identity: first-launch date stored once, locale tag cleaned', () async {
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(InstallIdentity.installedAtKey), identity.installedAt.millisecondsSinceEpoch);
    expect((await InstallIdentity.load()).installedAt, identity.installedAt);
    expect(InstallIdentity.localeTag('en_US.UTF-8'), 'en_US');
    expect(InstallIdentity.localeTag('sr_RS@latin'), 'sr_RS');
    expect(InstallIdentity.localeTag(''), 'und');
  });

  test('days since install counts local calendar days', () {
    final installed = DateTime(2026, 12, 1, 23, 50);
    expect(daysSinceInstall(installed, DateTime(2026, 12, 1, 23, 59)), 0);
    expect(daysSinceInstall(installed, DateTime(2026, 12, 2, 0, 5)), 1);
    expect(daysSinceInstall(installed, DateTime(2026, 12, 15)), 14);
    expect(daysSinceInstall(installed, DateTime(2026, 11, 30)), 0, reason: 'clock moved back');
  });

  test('sends identity, locale and the extra headers', () async {
    late http.BaseRequest seen;
    await client((r) async {
      seen = r;
      return http.Response('{}', 200);
    }, extra: () => {'X-Reminders': 'on'}).get('/auth/me');
    expect(seen.headers['X-Install-Id'], identity.installId);
    expect(seen.headers['X-Locale'], identity.locale);
    expect(seen.headers['X-Reminders'], 'on');
    expect(seen.headers['Authorization'], 'Bearer jwt');
  });

  group('401', () {
    late List<String?> sent;
    late List<String?> rejected;

    ApiClient renewing(String? Function() renew, {int okFrom = 2, String? token = 'old'}) {
      sent = [];
      rejected = [];
      return ApiClient(
        baseUrl: 'https://api.test/api/v1',
        identity: identity,
        tokenProvider: () => token,
        renewToken: (t) async {
          rejected.add(t);
          return renew();
        },
        httpClient: MockClient((r) async {
          sent.add('${r.headers['Authorization']} ${r.body}');
          return http.Response('{}', sent.length >= okFrom ? 200 : 401);
        }),
        errors: _Errors(),
      );
    }

    test('renews once and sends the same request again', () async {
      final r = await renewing(() => 'new').post('/a', body: {'x': 1});
      expect(r.isSuccess, isTrue);
      expect(sent, ['Bearer old {"x":1}', 'Bearer new {"x":1}']);
      expect(rejected, ['old']);
    });

    test('a second 401 is final', () async {
      final r = await renewing(() => 'new', okFrom: 99).get('/a');
      expect(r.failure, ApiFailure.unauthorized);
      expect((sent.length, rejected.length), (2, 1));
    });

    test('no new token, the same one, or a renewal that throws: no second request', () async {
      for (final renew in <String? Function()>[() => null, () => 'old', () => throw StateError('x')]) {
        final r = await renewing(renew).get('/a');
        expect(r.failure, ApiFailure.unauthorized);
        expect(sent.length, 1);
      }
    });

    test('a request without a session renews too; an anonymous one never does', () async {
      expect((await renewing(() => 'new', token: null).get('/a')).isSuccess, isTrue);
      expect(rejected, [null]);
      expect((await renewing(() => 'new').get('/a', authenticated: false)).failure, ApiFailure.unauthorized);
      expect(rejected, isEmpty);
    });
  });

  test('5xx and unparsable 2xx are non-fatals with the route, ids stripped', () async {
    final errors = _Errors();
    final r = await client((_) async => http.Response('oops', 503), errors: errors)
        .get('/friends/requests/3f2a9c1e-1111-4222-8333-444455556666/accept?x=1');
    expect(r.failure, ApiFailure.serverUnavailable);
    await client((_) async => http.Response('not json', 200), errors: errors).get('/leaderboards/daily/2026-12-15');
    expect(errors.reasons, ['api_serverUnavailable', 'api_badResponse']);
    expect(errors.keys.first, {'method': 'GET', 'path': '/friends/requests/:id/accept', 'status': 503});
    expect(errors.keys.last!['path'], '/leaderboards/daily/:id');
  });

  test('offline, timeouts, 401 and validation answers are not reported', () async {
    final errors = _Errors();
    await client((_) async => throw const SocketException('offline'), errors: errors).get('/a');
    await client((_) async => throw TimeoutException('slow'), errors: errors).get('/a');
    await client((_) async => http.Response('{}', 401), errors: errors).get('/a');
    await client((_) async => http.Response('{"error":"bad"}', 422), errors: errors).get('/a');
    expect(errors.reasons, isEmpty);
    await client((_) async => throw StateError('bug'), errors: errors).get('/a');
    expect(errors.reasons, ['api_unknown_error']);
  });
}
