import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/api/api_result.dart';
import 'package:jadewell_flutter_app/data/repositories/social_repository.dart';
import 'package:jadewell_flutter_app/state/session_controller.dart';
import 'package:jadewell_flutter_app/state/social_providers.dart';
import 'package:jadewell_flutter_app/ui/router.dart';
import 'package:jadewell_flutter_app/ui/screens/leaderboard/leaderboard_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/leaderboard/leaderboard_widgets.dart';
import 'package:jadewell_flutter_app/ui/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart' show Brightness, Size;

import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../meta_checks.dart';
import '../settings/harness.dart';

LeaderboardEntry _e(int rank, String name, int stars, int timeMs, {bool me = false}) => LeaderboardEntry(
  rank: rank,
  userId: 'u$rank',
  displayName: name,
  avatarColor: '#2E8B57',
  stars: stars,
  timeMs: timeMs,
  isMe: me,
);

final _daily = LeaderboardPage(
  totalPlayers: 143,
  layoutId: 'lotus',
  entries: [
    _e(1, 'Mira K.', 3, 298000),
    _e(2, 'tilewhisper', 3, 311000),
    _e(3, 'Kofi A.', 3, 326000),
    _e(4, 'Ines R.', 2, 340000),
    _e(5, 'lotuslover', 2, 352000),
  ],
  me: LeaderboardMe(entry: _e(27, 'Jade Otter', 2, 462000, me: true), topPercent: 18),
);

/// Answers after a moment, so the loading state can be seen.
class _SlowRepository extends FakeSocialRepository {
  _SlowRepository({super.failWith});

  @override
  Future<ApiResult<LeaderboardPage>> leaderboard(LeaderboardKind kind, DateTime utcNow) =>
      Future.delayed(const Duration(milliseconds: 100), () => super.leaderboard(kind, utcNow));
}

void main() {
  setUpAll(loadJwFonts);

  Future<void> pump(
    WidgetTester tester,
    FakeSocialRepository repo, {
    Brightness brightness = Brightness.light,
    Size size = const Size(390, 844),
  }) async {
    await pumpScreen(
      tester,
      const LeaderboardScreen(),
      brightness: brightness,
      size: size,
      overrides: [
        sessionProvider.overrideWith(() => FakeSession(const BackendSession(identity: guestIdentity, user: testUser))),
        socialRepositoryProvider.overrideWithValue(repo),
        socialClockProvider.overrideWithValue(() => DateTime.utc(2026, 11, 16, 9)),
      ],
    );
    await tester.pumpAndSettle();
  }

  testWidgets('podium, rows with stars and time, and the pinned You row', (tester) async {
    await pump(tester, FakeSocialRepository(pages: {LeaderboardKind.daily: _daily}));
    expect(find.text('Leaderboard'), findsOneWidget);
    expect(find.byType(Podium), findsOneWidget);
    expect(find.text('Mira K.'), findsOneWidget);
    expect(find.text('4:58'), findsOneWidget);
    expect(find.text('Ines R.'), findsOneWidget);
    expect(find.text('5:40'), findsOneWidget);
    // Everyone's stars: the three places are drawn, the rows use StarRow.
    expect(find.byType(StarRow), findsNWidgets(3));
    expect(find.text('Top 18% today'), findsOneWidget);
    expect(find.text('27'), findsOneWidget);
    expect(find.text('7:42'), findsOneWidget);
  });

  testWidgets('no entries shows the empty state with Play today', (tester) async {
    await pump(tester, FakeSocialRepository());
    expect(find.text('No times yet today'), findsOneWidget);
    expect(find.byType(JwMoment), findsOneWidget);
    await tester.tap(find.text("Play today's board"));
    await tester.pumpAndSettle();
    expect(find.text('route:${AppRoutes.dailyPlay}'), findsOneWidget);
  });

  testWidgets('a missing endpoint (404) shows the empty state, not an error', (tester) async {
    await pump(tester, FakeSocialRepository(failWith: ApiFailure.validation, failStatus: 404));
    expect(find.text('No times yet today'), findsOneWidget);
  });

  testWidgets('offline shows a retry', (tester) async {
    final repo = FakeSocialRepository(failWith: ApiFailure.offlineOrTransport, pages: {LeaderboardKind.daily: _daily});
    await pump(tester, repo);
    expect(find.text("You're offline"), findsOneWidget);
    repo.failWith = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Mira K.'), findsOneWidget);
  });

  testWidgets('switching tabs; Friends with no friends offers Add friends', (tester) async {
    await pump(
      tester,
      FakeSocialRepository(
        pages: {
          LeaderboardKind.daily: _daily,
          LeaderboardKind.friends: LeaderboardPage(entries: [_e(1, 'Jade Otter', 2, 462000, me: true)]),
        },
      ),
    );
    await tester.tap(find.text('This week'));
    await tester.pumpAndSettle();
    expect(find.text('No results yet this week'), findsOneWidget);

    await tester.tap(find.text('Friends'));
    await tester.pumpAndSettle();
    expect(find.text('No friends here yet'), findsOneWidget);
    await tester.tap(find.text('Add friends'));
    await tester.pumpAndSettle();
    expect(find.text('route:${AppRoutes.friends}'), findsOneWidget);
  });

  testWidgets('Friends: friends who have not finished today are not "no friends"', (tester) async {
    const mira = Friend(
      player: PlayerSummary(userId: 'u2', displayName: 'Mira K.'),
    );
    final repo = FakeSocialRepository(friendList: [mira]);
    await pump(tester, repo);
    await tester.tap(find.text('Friends'));
    await tester.pumpAndSettle();
    expect(find.text('No friends here yet'), findsNothing);
    expect(find.text('No times yet today'), findsOneWidget);
  });

  testWidgets('Friends: only your own result shows your own result', (tester) async {
    const mira = Friend(
      player: PlayerSummary(userId: 'u2', displayName: 'Mira K.'),
    );
    final me = _e(1, 'Jade Otter', 2, 462000, me: true);
    await pump(
      tester,
      FakeSocialRepository(
        friendList: [mira],
        pages: {
          LeaderboardKind.friends: LeaderboardPage(
            entries: [me],
            me: LeaderboardMe(entry: me),
          ),
        },
      ),
    );
    await tester.tap(find.text('Friends'));
    await tester.pumpAndSettle();
    expect(find.byType(Podium), findsOneWidget);
    expect(find.byType(YouRow), findsOneWidget);
  });

  for (final (failure, status) in [(ApiFailure.forbidden, 403), (ApiFailure.rateLimited, 429)]) {
    testWidgets('$status is an error with a retry, not an empty board', (tester) async {
      await pump(tester, FakeSocialRepository(failWith: failure, failStatus: status));
      expect(find.text('No times yet today'), findsNothing);
      expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  }

  testWidgets('Try again that fails again says so', (tester) async {
    await pump(tester, _SlowRepository(failWith: ApiFailure.offlineOrTransport));
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(tester.widget<JwMoment>(find.byType(JwMoment)).busy, isTrue);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("You're offline. Check your connection and try again."), findsOneWidget);
    expect(tester.widget<JwMoment>(find.byType(JwMoment)).busy, isFalse);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('going back to a tab loads it again', (tester) async {
    final pages = {LeaderboardKind.daily: _daily};
    await pump(tester, FakeSocialRepository(pages: pages));
    await tester.tap(find.text('This week'));
    await tester.pumpAndSettle();
    pages[LeaderboardKind.daily] = LeaderboardPage(entries: [_e(1, 'Newcomer', 3, 200000)]);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('Newcomer'), findsOneWidget);
  });

  testWidgets('keeps the last page when a refresh fails', (tester) async {
    final repo = FakeSocialRepository(pages: {LeaderboardKind.daily: _daily});
    await pump(tester, repo, brightness: Brightness.dark);
    repo.failWith = ApiFailure.timeout;
    await tester.tap(find.text('This week'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('Mira K.'), findsOneWidget, reason: 'cached in memory');
  });

  final full = LeaderboardPage(
    totalPlayers: 143,
    layoutId: 'lotus',
    entries: [
      _e(1, 'Mira K.', 3, 298000),
      _e(2, 'tilewhisper', 3, 311000),
      _e(3, 'Kofi A.', 3, 326000),
      _e(4, 'Ines R.', 2, 340000),
      _e(5, 'lotuslover', 2, 352000),
      _e(6, 'Theo M.', 2, 363000),
      _e(7, 'Sana', 1, 377000),
      _e(8, 'June P.', 1, 389000),
      _e(9, 'Rahul D. with a very long display name', 1, 3604000),
    ],
    me: LeaderboardMe(entry: _e(27, 'Jade Otter', 2, 462000, me: true), topPercent: 18),
  );
  for (final c in overflowCases()) {
    testWidgets('leaderboard layout · ${c.tag}: no overflow', (tester) async {
      applyCase(tester, c);
      await pump(tester, FakeSocialRepository(pages: {LeaderboardKind.daily: full}), size: c.size);
      await expectNoOverflow(tester);
      await resetApp(tester);
      await pump(tester, FakeSocialRepository(), size: c.size);
      await expectNoOverflow(tester);
    });
  }
  for (final b in Brightness.values) {
    testWidgets('leaderboard shots ${b.name}', skip: !shotsEnabled, (tester) async {
      await pump(tester, FakeSocialRepository(pages: {LeaderboardKind.daily: full}), brightness: b);
      await maybeShot(tester, 'leaderboard_${b.name}');
      await resetApp(tester);
      await pump(tester, FakeSocialRepository(), brightness: b);
      await maybeShot(tester, 'empty_leaderboard_${b.name}');
    });
  }
}
