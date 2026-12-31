import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jadewell_flutter_app/data/api/api_client.dart';
import 'package:jadewell_flutter_app/data/api/api_result.dart';
import 'package:jadewell_flutter_app/data/api/install_identity.dart';
import 'package:jadewell_flutter_app/data/api/session_store.dart';
import 'package:jadewell_flutter_app/platform/auth/auth_service.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart';
import 'package:jadewell_flutter_app/state/session_controller.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _offline = AuthException(AuthErrorKind.network, 'network-request-failed');

/// Firebase stand-in whose steps can fail.
class _Auth implements AuthService {
  _Auth({String? uid = 'a'}) : _current = uid == null ? null : _id(uid);

  static AuthIdentity _id(String uid, {bool guest = true}) =>
      AuthIdentity(uid: uid, isAnonymous: guest, providers: guest ? const [] : const ['google.com']);

  AuthIdentity? _current;
  Object? signInError;
  Object? tokenError;
  final _changes = StreamController<AuthIdentity?>.broadcast();

  @override
  AuthIdentity? get current => _current;
  @override
  Stream<AuthIdentity?> get changes => _changes.stream;

  @override
  Future<AuthIdentity> ensureSignedIn() async {
    if (_current == null && signInError != null) throw signInError!;
    return _current ??= _id('guest');
  }

  @override
  Future<String?> idToken({bool forceRefresh = false}) async {
    if (tokenError != null) throw tokenError!;
    return 'firebase-${_current?.uid}';
  }

  @override
  Future<AuthIdentity> signInWithGoogle() async {
    _current = _id('b', guest: false);
    _changes.add(_current);
    return _current!;
  }

  @override
  Future<AuthIdentity> signOutToGuest() async {
    _current = null;
    return ensureSignedIn();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// A JWT for [uid] that expires in a week.
String _jwt(String uid, [int n = 0]) {
  String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch ~/ 1000;
  return '${part({'alg': 'none'})}.${part({'exp': exp, 'sub': uid, 'n': n})}.sig';
}

Map<String, Object?> _user(String uid) => {
  'id': 'user-$uid',
  'username': 'player_$uid',
  'display_name': 'Player $uid',
  'friend_code': 'JW-7K3P9Q',
  'avatar_color': '#14897A',
  'auth_provider': 'anonymous',
  'is_anonymous': true,
  'email': '$uid@example.com',
};

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late InstallIdentity install;
  late SharedPreferences prefs;
  late List<String> requests;
  late bool backendUp;
  Completer<void>? holdExchange;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Jadewell',
      packageName: 'com.pranta.jadewell',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    install = await InstallIdentity.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    requests = [];
    backendUp = true;
    holdExchange = null;
  });

  var minted = 0;
  final valid = <String>{};
  Future<http.Response> backend(http.Request r) async {
    final path = r.url.path.replaceFirst('/api/v1', '');
    requests.add('${r.method} $path');
    if (!backendUp) throw const SocketException('offline');
    if (path == '/auth/firebase') {
      final uid = ((jsonDecode(r.body) as Map)['firebase_token'] as String).replaceFirst('firebase-', '');
      await holdExchange?.future;
      final token = _jwt(uid, ++minted);
      valid.add(token);
      return http.Response(jsonEncode({'access_token': token, 'is_new_user': false, 'user': _user(uid)}), 200);
    }
    final token = r.headers['Authorization']?.replaceFirst('Bearer ', '');
    if (!valid.contains(token)) return http.Response('{}', 401);
    final sub = (jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(token!.split('.')[1])))) as Map)['sub'];
    return http.Response(jsonEncode(_user(sub as String)), 200);
  }

  ProviderContainer container(_Auth auth) {
    final c = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        installIdentityProvider.overrideWithValue(install),
        authServiceProvider.overrideWithValue(auth),
        apiClientProvider.overrideWith((ref) {
          final store = ref.watch(sessionStoreProvider);
          return ApiClient(
            baseUrl: 'https://api.test/api/v1',
            identity: install,
            tokenProvider: () => store.token,
            renewToken: (t) => ref.read(sessionProvider.notifier).renewToken(t),
            httpClient: MockClient(backend),
          );
        }),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));

  Future<ProviderContainer> start(_Auth auth) async {
    final c = container(auth);
    try {
      await c.read(sessionProvider.future);
    } on AuthException {
      // the test looks at the error state
    }
    await settle();
    return c;
  }

  BackendSession session(ProviderContainer c) => c.read(sessionProvider).value!;

  /// A valid token as the last run left it.
  Future<String> saveToken(String uid) async {
    final token = _jwt(uid);
    valid.add(token);
    await SessionStore(prefs).save(token: token, userId: 'user-$uid', firebaseUid: uid);
    return token;
  }

  test("start-up reuses this player's token", () async {
    await saveToken('a');
    final c = await start(_Auth());
    expect(requests, ['GET /auth/me']);
    expect(session(c).isOnline, isTrue);
  });

  test("another player's token, or one of unknown owner, is never used", () async {
    await saveToken('someone-else');
    final c = await start(_Auth());
    expect(requests, ['POST /auth/firebase']);
    expect(session(c).user!.id, 'user-a');
    expect(SessionStore(prefs).firebaseUid, 'a');

    await prefs.remove('backend_firebase_uid'); // as saved by 2.0.0
    requests.clear();
    await start(_Auth());
    expect(requests, ['POST /auth/firebase']);
  });

  test('switching account while the backend is down drops the old token and profile', () async {
    final c = await start(_Auth());
    expect(session(c).user!.id, 'user-a');
    backendUp = false;
    await c.read(sessionProvider.notifier).signInWithGoogle();
    await settle();
    expect(session(c).identity.uid, 'b');
    expect((session(c).user, session(c).lastFailure), (null, ApiFailure.offlineOrTransport));
    expect(SessionStore(prefs).token, isNull);

    backendUp = true;
    await c.read(sessionProvider.notifier).ensureBackendSession(force: true);
    expect(session(c).user!.id, 'user-b');
  });

  test('switching account during an exchange ends with the new account', () async {
    holdExchange = Completer<void>();
    final auth = _Auth();
    final c = await start(auth);
    final done = c.read(sessionProvider.notifier).signInWithGoogle();
    await settle();
    holdExchange!.complete();
    await done;
    await settle();
    expect(session(c).user!.id, 'user-b');
    expect((SessionStore(prefs).userId, SessionStore(prefs).firebaseUid), ('user-b', 'b'));
  });

  test('a Firebase token error is a failed session, not an uncaught one', () async {
    final auth = _Auth()..tokenError = _offline;
    final c = await start(auth);
    expect(session(c).lastFailure, ApiFailure.offlineOrTransport);
    auth.tokenError = StateError('plugin');
    await c.read(sessionProvider.notifier).ensureBackendSession(force: true);
    expect(session(c).lastFailure, ApiFailure.unauthorized);
  });

  test('first start offline: an error, then coming back to the app signs in', () async {
    final auth = _Auth(uid: null)..signInError = _offline;
    final c = await start(auth);
    expect(c.read(sessionProvider).hasError, isTrue);
    // A retry that fails too must not throw.
    await c.read(sessionProvider.notifier).ensureBackendSession(force: true);
    expect(c.read(sessionProvider).hasError, isTrue);

    auth.signInError = null;
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(s);
    }
    await settle();
    expect(session(c).isOnline, isTrue);
  });

  test('retryIfOffline leaves a working session alone', () async {
    final c = await start(_Auth());
    requests.clear();
    c.read(sessionProvider.notifier).retryIfOffline();
    await settle();
    expect(requests, isEmpty);
  });

  test('signing out offline ends the old session', () async {
    final auth = _Auth();
    final c = await start(auth);
    auth.signInError = _offline;
    await expectLater(c.read(sessionProvider.notifier).signOut(), throwsA(isA<AuthException>()));
    expect(SessionStore(prefs).token, isNull);
    expect(c.read(sessionProvider).hasError, isTrue);
  });

  test('a 401 for an old token keeps the new one; for the current one it renews', () async {
    final c = await start(_Auth());
    final n = c.read(sessionProvider.notifier);
    final token = SessionStore(prefs).token;
    requests.clear();
    expect(await n.renewToken('old'), token);
    expect(requests, isEmpty);

    // Within a minute of the last exchange there is no other one.
    expect(await n.renewToken(token), isNull);
    expect(requests, isEmpty);
    expect(session(c).user, isNotNull);

    // Without any token the next request may try at once.
    expect(await n.renewToken(null), isNotNull);
    expect(requests, ['POST /auth/firebase']);
  });

  test('a revoked token is renewed inside the request that found out', () async {
    final token = await saveToken('a');
    valid.remove(token);
    final c = await start(_Auth());
    expect(requests, ['GET /auth/me', 'POST /auth/firebase', 'GET /auth/me']);
    expect(session(c).isOnline, isTrue);
  });

  test('the profile stays known offline, without the email, and never for another player', () async {
    await start(_Auth());
    expect(prefs.getString('backend_profile'), isNot(contains('example.com')));
    backendUp = false;
    final c = await start(_Auth());
    expect(session(c).user!.friendCode, 'JW-7K3P9Q');
    expect(session(c).isOnline, isFalse);
    expect(SessionStore(prefs).profileFor('b'), isNull);
  });
}
