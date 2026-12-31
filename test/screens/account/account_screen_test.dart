import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/api/api_result.dart';
import 'package:jadewell_flutter_app/data/api/auth_api.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/platform/auth/auth_service.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/state/session_controller.dart';
import 'package:jadewell_flutter_app/ui/screens/account/account_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/settings/screen_chrome.dart' show JwTextField;
import 'package:material_ui/material_ui.dart' show Brightness, Size, ValueKey;

import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../meta_checks.dart';
import '../settings/harness.dart';

/// No Firebase user at all, and no way to get one.
class _BrokenSession extends FakeSession {
  _BrokenSession() : super(const BackendSession(identity: guestIdentity));

  @override
  Future<BackendSession> build() async => throw const AuthException(AuthErrorKind.network);
}

/// Something other than an [AuthException] comes out of the email sign-in.
class _CrashingSession extends FakeSession {
  _CrashingSession() : super(const BackendSession(identity: guestIdentity, user: testUser));

  @override
  Future<void> linkEmail(String email, String password) async => throw StateError('plugin');
}

class _FakeAuthApi implements AuthApi {
  _FakeAuthApi({this.saveError});

  /// The server's 422 text for a save.
  final String? saveError;
  final checks = <String, Completer<ApiResult<UsernameAvailability>>>{};

  @override
  Future<ApiResult<UsernameAvailability>> checkUsername(String username) => (checks[username] = Completer()).future;

  @override
  Future<ApiResult<BackendUser>> updateProfile({String? displayName, String? avatarColor, String? username}) async =>
      ApiResult.failed(ApiFailure.validation, statusCode: 422, message: saveError);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late RecordingAnalytics analytics;

  setUpAll(loadJwFonts);
  setUp(() => analytics = RecordingAnalytics());

  Future<FakeSession> pump(
    WidgetTester tester,
    BackendSession session, {
    AuthException? linkError,
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
  }) async {
    final fake = FakeSession(session, linkError: linkError);
    await pumpScreen(
      tester,
      const AccountScreen(),
      size: size,
      brightness: brightness,
      overrides: [sessionProvider.overrideWith(() => fake), analyticsProvider.overrideWithValue(analytics)],
    );
    await tester.pump();
    return fake;
  }

  testWidgets('guest: profile, explainer and link buttons (no Apple on Android)', (tester) async {
    await pump(tester, const BackendSession(identity: guestIdentity, user: testUser));
    expect(find.text('Jade Otter'), findsOneWidget);
    expect(find.text('@jade_otter_42'), findsOneWidget);
    expect(find.text('JW-7K3P9Q'), findsOneWidget);
    expect(find.textContaining('Your progress is saved on this device'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with email'), findsOneWidget);
    expect(find.text('Continue with Apple'), findsNothing);
    expect(find.text('Sign out'), findsNothing);
  });

  testWidgets('guest on iOS also gets Apple', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pump(tester, const BackendSession(identity: guestIdentity, user: testUser));
    expect(find.text('Continue with Apple'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('linked: providers and Sign out, no link buttons', (tester) async {
    await pump(tester, const BackendSession(identity: googleIdentity, user: testUser));
    expect(find.text('Signed in with'), findsOneWidget);
    expect(find.text('Google'), findsOneWidget);
    expect(find.text('mei@example.com'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    expect(find.text('Continue with Google'), findsNothing);
  });

  testWidgets('linking Google logs account_linked with the provider only', (tester) async {
    final fake = await pump(tester, const BackendSession(identity: guestIdentity, user: testUser));
    await tester.tap(find.text('Continue with Google'));
    await tester.pump();
    expect(fake.calls, contains('linkGoogle'));
    expect(analytics.events.single.$1, AnalyticsEvents.accountLinked);
    expect(analytics.events.single.$2, {'provider': 'google'});
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('credential in use offers signing in to that account instead', (tester) async {
    final fake = await pump(
      tester,
      const BackendSession(identity: guestIdentity, user: testUser),
      linkError: const AuthException(AuthErrorKind.credentialInUse),
    );
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(find.text('Already has an account'), findsOneWidget);
    expect(find.textContaining("won't be merged"), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(fake.calls, ['linkGoogle', 'signInWithGoogle']);
    expect(analytics.events.single.$1, AnalyticsEvents.accountLinkFailed);
    expect(analytics.events.single.$2, {'provider': 'google', 'kind': 'credentialInUse', 'flow': 'link'});
  });

  testWidgets('sign out asks first', (tester) async {
    final fake = await pump(tester, const BackendSession(identity: googleIdentity, user: testUser));
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.text('Sign out').last);
    await tester.pumpAndSettle();
    expect(fake.calls, contains('signOut'));
  });

  testWidgets('privacy policy link opens the in-app document', (tester) async {
    await pump(tester, const BackendSession(identity: guestIdentity, user: testUser));
    await tester.scrollUntilVisible(find.text('Privacy policy'), 200);
    await tester.tap(find.text('Privacy policy'));
    await tester.pumpAndSettle();
    expect(find.text('route:/legal/privacy'), findsOneWidget);
  });

  group('delete account', () {
    Future<void> openDialog(WidgetTester tester) async {
      await tester.scrollUntilVisible(find.text('Delete account'), 200);
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();
    }

    testWidgets('guest: confirm explains what goes, no Restore note; Cancel keeps everything', (tester) async {
      final fake = await pump(tester, const BackendSession(identity: guestIdentity, user: testUser));
      await openDialog(tester);
      expect(find.text('Delete your account?'), findsOneWidget);
      expect(find.textContaining('profile, results, friends, leaderboard entries and sign-in'), findsOneWidget);
      expect(find.textContaining("can't be undone"), findsOneWidget);
      expect(find.textContaining('Restore'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fake.calls, isNot(contains('deleteAccount')));
    });

    testWidgets('signed in: mentions Restore; Delete deletes, goes home and confirms', (tester) async {
      final fake = await pump(tester, const BackendSession(identity: googleIdentity, user: testUser));
      await openDialog(tester);
      expect(find.textContaining('use Restore purchase on the Remove ads & Plus screen'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('deleteAccount'));
      expect(find.text('route:/home'), findsOneWidget);
      expect(find.text('Your account was deleted'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    for (final (outcome, toast) in [
      (DeleteAccountOutcome.offline, "You're offline. Check your connection and try again."),
      (DeleteAccountOutcome.failed, "Your account couldn't be deleted. Please try again."),
    ]) {
      testWidgets('${outcome.name}: stays on the account screen with an error toast', (tester) async {
        final fake = await pump(tester, const BackendSession(identity: guestIdentity, user: testUser));
        fake.deleteOutcome = outcome;
        await openDialog(tester);
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(find.text('route:/home'), findsNothing);
        expect(find.text('Account'), findsOneWidget);
        expect(find.text(toast), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      });
    }
  });

  testWidgets('offline without a backend profile still renders', (tester) async {
    await pump(tester, const BackendSession(identity: guestIdentity));
    expect(find.text('Guest'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets('no session at all: Retry is offered, and says when it fails', (tester) async {
    final fake = _BrokenSession();
    await pumpScreen(tester, const AccountScreen(), overrides: [sessionProvider.overrideWith(() => fake)]);
    await tester.pumpAndSettle();
    expect(find.text('Offline: profile not loaded'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(fake.calls, ['ensure']);
    expect(find.text("You're offline. Check your connection and try again."), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('email sheet: an unexpected error shows a message and frees the button', (tester) async {
    await pumpScreen(
      tester,
      const AccountScreen(),
      overrides: [sessionProvider.overrideWith(_CrashingSession.new), analyticsProvider.overrideWithValue(analytics)],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue with email'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('email-field')), 'mei@example.com');
    await tester.enterText(find.byKey(const ValueKey('password-field')), 'secret1');
    for (var i = 1; i <= 2; i++) {
      await tester.tap(find.byKey(const ValueKey('email-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
      expect(analytics.events.length, i, reason: 'not stuck busy');
    }
  });

  group('edit profile', () {
    Future<void> open(WidgetTester tester, _FakeAuthApi api) async {
      await pumpScreen(
        tester,
        const AccountScreen(),
        overrides: [
          sessionProvider.overrideWith(
            () => FakeSession(const BackendSession(identity: guestIdentity, user: testUser)),
          ),
          authApiProvider.overrideWithValue(api),
        ],
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit profile'));
      await tester.pumpAndSettle();
    }

    Future<void> type(WidgetTester tester, String username) async {
      await tester.enterText(find.byType(JwTextField).last, username);
      await tester.pump(const Duration(milliseconds: 450));
    }

    testWidgets('a late answer about the old text does not mark the new one', (tester) async {
      final api = _FakeAuthApi();
      await open(tester, api);
      await type(tester, 'free_name');
      await tester.enterText(find.byType(JwTextField).last, 'free_name_2');
      await tester.pump();
      api.checks['free_name']!.complete(ApiResult.success((available: true, reason: null)));
      await tester.pump();
      await tester.pump();
      expect(find.text('Available'), findsNothing);
      await tester.pump(const Duration(milliseconds: 450));
      api.checks['free_name_2']!.complete(ApiResult.success((available: false, reason: 'taken')));
      await tester.pump();
      await tester.pump();
      expect(find.text('That username is taken'), findsOneWidget);
    });

    for (final (server, shown) in [
      ('That username is reserved', 'That username is reserved'),
      (
        'You can change your username again after 2026-12-20 12:00 UTC',
        RegExp(r'^You can change your username again on .*Dec 20.*\.$'),
      ),
      ('Validation failed', '3–20 letters, numbers or _, starting with a letter.'),
    ]) {
      testWidgets('422 "$server" is shown in the app\'s words', (tester) async {
        final api = _FakeAuthApi(saveError: server);
        await open(tester, api);
        await type(tester, 'new_name');
        api.checks['new_name']!.complete(ApiResult.success((available: true, reason: null)));
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(shown is String ? find.text(shown) : find.textContaining(shown), findsOneWidget);
      });
    }
  });

  test('display name rule matches the backend', () {
    expect(DisplayNames.isValid('Jade Otter'), isTrue);
    expect(DisplayNames.isValid('mei_92.k-x'), isTrue);
    expect(DisplayNames.isValid('Ré'), isFalse, reason: 'too short');
    expect(DisplayNames.isValid('Renée Ü'), isTrue, reason: 'any script');
    expect(DisplayNames.isValid('a' * 21), isFalse);
    expect(DisplayNames.isValid('two  spaces'), isFalse);
    expect(DisplayNames.isValid('emoji 😀'), isFalse);
  });

  const sessions = {
    'guest': BackendSession(identity: guestIdentity, user: testUser),
    'linked': BackendSession(identity: googleIdentity, user: testUser),
  };
  for (final c in overflowCases()) {
    testWidgets('account layout · ${c.tag}: no overflow', (tester) async {
      applyCase(tester, c);
      final l = caseL10n(c);
      for (final s in sessions.values) {
        await resetApp(tester);
        await pump(tester, s, size: c.size);
        await tester.pumpAndSettle();
        await expectNoOverflow(tester);
      }
      // The edit profile sheet.
      await tester.tap(find.bySemanticsLabel(l.accountEditProfile));
      await tester.pumpAndSettle();
      await expectNoOverflow(tester);
      // The delete confirmation, with the Restore note (signed in, the longest).
      await resetApp(tester);
      await pump(tester, sessions['linked']!, size: c.size);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text(l.accountDelete), 200);
      await tester.tap(find.text(l.accountDelete));
      await tester.pumpAndSettle();
      expect(find.text(l.accountDeleteTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  for (final b in Brightness.values) {
    testWidgets('account shots ${b.name}', skip: !shotsEnabled, (tester) async {
      for (final s in sessions.entries) {
        await resetApp(tester);
        await pump(tester, s.value, brightness: b, size: const Size(390, 1000));
        await tester.pumpAndSettle();
        await maybeShot(tester, 'account_${s.key}_${b.name}');
      }
      await tester.tap(find.bySemanticsLabel('Edit profile'));
      await tester.pumpAndSettle();
      await maybeShot(tester, 'account_edit_${b.name}');
      await resetApp(tester);
      await pump(tester, sessions['linked']!, brightness: b, size: const Size(390, 1000));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Delete account'), 200);
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();
      await maybeShot(tester, 'account_delete_${b.name}');
    });
  }
}
