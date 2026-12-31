import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/api/api_result.dart';
import '../data/api/auth_api.dart';
import '../platform/auth/auth_service.dart';
import 'app_providers.dart';
import 'data_providers.dart';
import 'entitlement_providers.dart';
import 'platform_providers.dart';

/// The player's backend session. Offline-first: the app works without it;
/// it is established opportunistically and retried on demand.
class BackendSession {
  const BackendSession({
    required this.identity,
    this.user,
    this.isNewUser = false,
    this.lastFailure,
    this.fromCache = false,
  });

  /// Firebase identity (always present once signed in, even offline).
  final AuthIdentity identity;

  /// Backend profile, null until the first successful exchange ever.
  final BackendUser? user;

  /// [user] is the copy from last time; the backend hasn't answered yet.
  final bool fromCache;
  final bool isNewUser;

  /// Why the last backend attempt failed, if it did.
  final ApiFailure? lastFailure;

  bool get isOnline => user != null && !fromCache && lastFailure == null;
}

/// How Settings > Account > Delete account ended.
enum DeleteAccountOutcome {
  /// Server account gone, device wiped, a fresh guest started.
  deleted,

  /// The player backed out (the Apple re-authentication sheet); nothing changed.
  cancelled,

  /// No connection; nothing changed.
  offline,

  /// The server refused or failed; nothing changed.
  failed,
}

final sessionProvider = AsyncNotifierProvider<SessionController, BackendSession>(SessionController.new);

/// Firebase guest sign-in → `POST /auth/firebase` → JWT (snake-classic flow).
class SessionController extends AsyncNotifier<BackendSession> {
  Future<void>? _inFlight;
  DateTime? _lastExchange;
  StreamSubscription<AuthIdentity?>? _authSub;
  String? _exchangedUid;

  /// How often a session that isn't online is tried again in the background
  /// (and once whenever the app returns to the foreground).
  static const retryEvery = Duration(minutes: 2);

  AuthService get _auth => ref.read(authServiceProvider);

  @override
  Future<BackendSession> build() async {
    ref.keepAlive();
    _authSub = _auth.changes.listen(_onAuthChanged);
    final lifecycle = AppLifecycleListener(onResume: retryIfOffline);
    final retry = Timer.periodic(retryEvery, (_) => retryIfOffline());
    ref.onDispose(() {
      unawaited(_authSub?.cancel());
      lifecycle.dispose();
      retry.cancel();
    });

    final identity = await _auth.ensureSignedIn();
    final store = ref.read(sessionStoreProvider);
    final cached = store.profileFor(identity.uid);
    final session = BackendSession(identity: identity, user: cached, fromCache: cached != null);

    // A stored token for this same Firebase user: use it and refresh the
    // profile in the background, without blocking start-up.
    if (store.hasUsableTokenFor(identity.uid)) {
      _exchangedUid = identity.uid;
      unawaited(Future(refreshProfile));
      return session;
    }
    unawaited(Future(() => ensureBackendSession(force: true)));
    return session;
  }

  /// Exchanges the Firebase token for a backend JWT. Coalesced (one request
  /// at a time) and rate-limited to once a minute unless [force]d.
  Future<void> ensureBackendSession({bool force = false}) {
    if (_inFlight != null) return _inFlight!;
    final last = _lastExchange;
    if (!force && last != null && DateTime.now().difference(last) < const Duration(minutes: 1)) {
      return Future.value();
    }
    return _inFlight = _exchange(forceRefreshToken: force).whenComplete(() => _inFlight = null);
  }

  /// Tries again when the last attempt failed (or there never was one).
  void retryIfOffline() {
    if (!(state.value?.isOnline ?? false)) unawaited(ensureBackendSession(force: true));
  }

  /// Called by the API client on a 401 for a request sent with [rejected].
  /// Returns the token to retry with, or null when there is none.
  Future<String?> renewToken(String? rejected) async {
    final store = ref.read(sessionStoreProvider);
    // A late answer to an old token: the session was renewed meanwhile.
    if (store.token != null && store.token != rejected) return store.token;
    if (store.token != null) await store.dropToken();
    // Asked for something without any session: worth a try right away. A
    // token refused straight after it was minted would only be refused again.
    await ensureBackendSession(force: rejected == null);
    return ref.mounted ? store.token : null;
  }

  Future<void> _exchange({bool forceRefreshToken = false}) async {
    _lastExchange = DateTime.now();
    // Signing in, out or linking while an exchange runs makes its answer
    // outdated: go again for whoever is signed in now.
    for (var i = 0; i < 3; i++) {
      final used = await _exchangeOnce(forceRefreshToken: forceRefreshToken);
      if (used == null || !ref.mounted) return;
      final now = _auth.current;
      if (now == null || (now.uid == used.uid && now.providers.length == used.providers.length)) return;
    }
  }

  /// One exchange; never throws. Returns the identity it was for, or null
  /// when nobody could be signed in.
  Future<AuthIdentity?> _exchangeOnce({required bool forceRefreshToken}) async {
    final store = ref.read(sessionStoreProvider);
    AuthIdentity? identity;
    ApiResult<AuthResult> result;
    try {
      identity = _auth.current ?? await _auth.ensureSignedIn();
      // Never act for this player with another player's token.
      if (store.token != null && store.firebaseUid != identity.uid) await store.clear();
      final idToken = await _auth.idToken(forceRefresh: forceRefreshToken);
      result = idToken == null
          ? ApiResult.failed(ApiFailure.unauthorized)
          : await ref.read(authApiProvider).exchangeFirebaseToken(idToken);
    } on Object catch (e, st) {
      debugPrint('session: Firebase sign-in or token failed ($e)');
      if (!ref.mounted) return null;
      if (identity == null) {
        _nobodySignedIn(e, st);
        return null;
      }
      final offline = e is AuthException && e.kind == AuthErrorKind.network;
      result = ApiResult.failed(offline ? ApiFailure.offlineOrTransport : ApiFailure.unauthorized);
    }
    if (!ref.mounted) return null;
    // Outdated: _exchange goes again.
    if (_auth.current != null && _auth.current!.uid != identity.uid) return identity;

    if (!result.isSuccess) {
      debugPrint('session: backend exchange failed (${result.failure!.name}, ${result.statusCode})');
      _failed(identity, result.failure!);
      return identity;
    }
    final auth = result.value!;
    await store.save(token: auth.accessToken, userId: auth.user.id, firebaseUid: identity.uid);
    await store.saveProfile(identity.uid, auth.user);
    if (!ref.mounted) return null;
    _exchangedUid = identity.uid;
    debugPrint('session: backend user ${auth.user.username} (${auth.user.friendCode}) new=${auth.isNewUser}');
    state = AsyncData(BackendSession(identity: identity, user: auth.user, isNewUser: auth.isNewUser));
    return identity;
  }

  /// Not online: keeps the profile already known for this same player.
  void _failed(AuthIdentity identity, ApiFailure failure) {
    final last = state.value;
    final user = last != null && last.identity.uid == identity.uid ? last.user : null;
    state = AsyncData(BackendSession(identity: identity, user: user, lastFailure: failure));
  }

  /// Firebase has no user and couldn't make a guest (offline): there is no
  /// session at all until a retry works.
  void _nobodySignedIn(Object e, StackTrace st) {
    _exchangedUid = null;
    state = AsyncError(e, st);
  }

  /// Re-reads `/auth/me` (e.g. after a profile edit); cheaper than a re-exchange.
  Future<void> refreshProfile() async {
    final uid = _auth.current?.uid;
    final result = await ref.read(authApiProvider).me();
    if (!ref.mounted) return;
    final identity = _auth.current;
    // The account changed meanwhile: its own exchange sets the state.
    if (identity == null || identity.uid != uid) return;
    if (result.isSuccess) {
      state = AsyncData(BackendSession(identity: identity, user: result.value));
      await ref.read(sessionStoreProvider).saveProfile(identity.uid, result.value!);
    } else if (result.failure != ApiFailure.unauthorized) {
      // A 401 already went through renewToken, which set the state.
      _failed(identity, result.failure!);
    }
  }

  void _onAuthChanged(AuthIdentity? identity) {
    // Linking keeps the uid but changes providers; signing in to another
    // account changes the uid. Either way the backend row must be updated.
    if (identity == null) return;
    final current = state.value;
    final providersChanged = current != null && current.identity.providers.length != identity.providers.length;
    if (identity.uid != _exchangedUid || providersChanged) {
      unawaited(ensureBackendSession(force: true));
    }
  }

  // ---- account actions used by the Account screen ----

  Future<void> linkGoogle() => _afterAuth(_auth.linkGoogle);
  Future<void> linkApple() => _afterAuth(_auth.linkApple);
  Future<void> linkEmail(String email, String password) =>
      _afterAuth(() => _auth.linkEmailPassword(email: email, password: password));
  Future<void> signInWithGoogle() => _afterAuth(_auth.signInWithGoogle);
  Future<void> signInWithApple() => _afterAuth(_auth.signInWithApple);
  Future<void> signInWithEmail(String email, String password) =>
      _afterAuth(() => _auth.signInWithEmailPassword(email: email, password: password));
  Future<void> signOut() => _afterAuth(_auth.signOutToGuest);

  /// Settings > Account > Delete account (PRIVACY.md §9). Deletes the
  /// server account first; only when that succeeded is the device wiped
  /// (progress, saved games, results, daily entries, streak, the unsent
  /// outbox, the local entitlement; device settings stay), the player signed
  /// out of Google/Apple/Firebase and a fresh guest started, as on sign-out.
  /// Any failure before the server confirms leaves everything as it was.
  ///
  /// Pending store verifications (SharedPreferences) are deliberately kept:
  /// they belong to the store purchase, not to the account, and dropping one
  /// could miss Google Play's 3-day acknowledgement (an automatic refund).
  /// They verify again under the new guest.
  Future<DeleteAccountOutcome> deleteAccount() async {
    try {
      await _auth.prepareAccountDeletion();
    } on AuthException catch (e) {
      debugPrint('session: delete account stopped before the server (${e.kind.name})');
      return switch (e.kind) {
        AuthErrorKind.cancelled => DeleteAccountOutcome.cancelled,
        AuthErrorKind.network => DeleteAccountOutcome.offline,
        _ => DeleteAccountOutcome.failed,
      };
    }

    final api = ref.read(authApiProvider);
    var result = await api.deleteAccount();
    if (result.failure == ApiFailure.unauthorized) {
      // The JWT expired: re-mint it once and retry.
      await ensureBackendSession(force: true);
      result = await api.deleteAccount();
    }
    if (!result.isSuccess && !AuthApi.isAccountGone(result)) {
      debugPrint('session: delete account failed (${result.failure!.name}, ${result.statusCode})');
      return switch (result.failure!) {
        ApiFailure.offlineOrTransport || ApiFailure.timeout => DeleteAccountOutcome.offline,
        _ => DeleteAccountOutcome.failed,
      };
    }

    // The server account is gone. Wipe the device before the new guest gets
    // a session, so nothing in the outbox can reach the new account.
    await ref.read(progressRepositoryProvider).wipeForDeletedAccount();
    await ref.read(entitlementRepositoryProvider).clear();
    await ref.read(sessionStoreProvider).clear();
    _exchangedUid = null;
    try {
      await _auth.signOutToGuest();
      await ensureBackendSession(force: true);
    } on Object catch (e, st) {
      // Deleted all the same; the guest session is retried on the next launch
      // or from the Account screen.
      debugPrint('session: new guest after deletion failed ($e)');
      ref.read(crashReporterProvider).recordNonFatal(e, st, reason: 'session_guest_after_delete');
      if (_auth.current == null) _nobodySignedIn(e, st);
    }
    return DeleteAccountOutcome.deleted;
  }

  Future<void> _afterAuth(Future<AuthIdentity> Function() action) async {
    try {
      await action(); // AuthException propagates to the UI
    } on Object catch (e, st) {
      // Signed out, but no new guest (offline): the old session is over.
      if (_auth.current == null) {
        await ref.read(sessionStoreProvider).clear();
        _nobodySignedIn(e, st);
      }
      rethrow;
    }
    await ensureBackendSession(force: true);
  }
}
