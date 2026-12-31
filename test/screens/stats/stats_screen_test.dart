import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/catalogue.dart';
import 'package:jadewell_flutter_app/data/models/progress.dart';
import 'package:jadewell_flutter_app/data/repositories/asset_catalogue_repository.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/ui/screens/stats/stats_screen.dart';
import 'package:jadewell_flutter_app/ui/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart' show Brightness, Scrollable, Size, ValueKey;

import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../home/screen_harness.dart';
import '../meta_checks.dart';

late Catalogue _real;

void main() {
  setUpAll(() async {
    await loadJwFonts();
    _real = await AssetCatalogueRepository().load();
  });

  Future<void> pumpStats(
    WidgetTester tester,
    PlayerStats stats,
    Map<String, LayoutProgress> progress, {
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    Catalogue? catalogue,
  }) async {
    await pumpScreen(
      tester,
      initial: '/stats',
      size: size,
      brightness: brightness,
      screens: {'/stats': (_) => StatsScreen(clock: () => DateTime(2026, 11, 15))},
      overrides: [
        catalogueRepositoryProvider.overrideWithValue(FakeCatalogueRepository(catalogue ?? testCatalogue())),
        statsProvider.overrideWith((ref) => Stream.value(stats)),
        dailyProvider.overrideWith(
          (ref) => Stream.value(
            DailyStatus(
              date: '2026-11-15',
              layoutId: 'lotus',
              seed: 1,
              streak: stats.currentStreak,
              weekDone: [for (var i = 0; i < 7; i++) i < 6 && i >= 6 - stats.currentStreak],
            ),
          ),
        ),
        progressProvider.overrideWith((ref) => Stream.value(progress)),
      ],
    );
    await tester.pumpAndSettle();
  }

  testWidgets('empty stats show the way to a first board', (tester) async {
    await pumpStats(tester, const PlayerStats(), const {});
    expect(find.byType(JwMoment), findsOneWidget);
    expect(find.text('Your story starts here'), findsOneWidget);
    expect(find.text('Last 7 days'), findsNothing);
    await tester.tap(find.text('Play your first board'));
    await tester.pumpAndSettle();
    expect(find.text('route:/game/pyramid'), findsOneWidget);
  });

  testWidgets('filled stats: cards, chart and sorted best times', (tester) async {
    await pumpStats(
      tester,
      const PlayerStats(
        gamesPlayed: 58,
        boardsCleared: 41,
        tilesMatched: 6212,
        currentStreak: 5,
        bestStreak: 12,
        last7Days: [3, 5, 2, 6, 4, 7, 5],
      ),
      const {
        'fortress': LayoutProgress(layoutId: 'fortress', bestTimeMs: 662000, clears: 1, bestStars: 1),
        'pyramid': LayoutProgress(layoutId: 'pyramid', bestTimeMs: 228000, clears: 2, bestStars: 3),
        'turtle': LayoutProgress(layoutId: 'turtle', savedFraction: 0.2),
      },
    );
    expect(find.byType(JwMoment), findsNothing);
    expect(find.text('58'), findsOneWidget);
    expect(find.text('6,212'), findsOneWidget);
    expect(find.text('Day streak · best 12'), findsOneWidget);
    expect(find.text('32 games'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Fortress'), 200);
    expect(tester.getTopLeft(find.text('Pyramid')).dy, lessThan(tester.getTopLeft(find.text('Fortress')).dy));
    expect(find.text('3:48'), findsOneWidget);
    expect(find.text('11:02'), findsOneWidget);
    expect(find.text('Turtle'), findsNothing);
  });

  const full = PlayerStats(
    gamesPlayed: 58,
    boardsCleared: 41,
    tilesMatched: 6212,
    currentStreak: 5,
    bestStreak: 12,
    last7Days: [3, 5, 2, 6, 4, 7, 5],
    timePlayedMs: 58 * 251000,
    clearTimeMs: 41 * 275000,
    starsEarned: 96,
    noHelpClears: 9,
    dailiesCleared: 17,
    longestMatchStreak: 14,
    hintsUsed: 63,
    undos: 48,
    shufflesUsed: 11,
  );
  const times = {
    'pyramid': LayoutProgress(layoutId: 'pyramid', bestTimeMs: 228000, clears: 2, bestStars: 3),
    'turtle': LayoutProgress(layoutId: 'turtle', bestTimeMs: 408000, clears: 1, bestStars: 2),
    'crab': LayoutProgress(layoutId: 'crab', bestTimeMs: 375000, clears: 1, bestStars: 2),
    'fortress': LayoutProgress(layoutId: 'fortress', bestTimeMs: 662000, clears: 1, bestStars: 1),
  };
  testWidgets('more numbers: time, win rate, stars, the collection and how you play', (tester) async {
    await pumpStats(tester, full, times, catalogue: _real);
    // Each name on two lines.
    expect(find.text('Games\nplayed'), findsOneWidget);
    expect(find.text('Boards\ncleared'), findsOneWidget);
    expect(find.text('Tiles\nmatched'), findsOneWidget);
    expect(find.text('4:02:38'), findsOneWidget);
    expect(find.text('71%'), findsOneWidget);
    expect(find.text('96'), findsOneWidget);
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.byKey(const ValueKey('stats-chapter-creatures')), 200, scrollable: list);
    expect(find.text('3 / 4'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Shuffles used'), 200, scrollable: list);
    expect(find.text('4:35'), findsOneWidget); // the average
    expect(find.text('14'), findsOneWidget);
  });

  for (final c in overflowCases()) {
    testWidgets('stats layout · ${c.tag}: no overflow', (tester) async {
      applyCase(tester, c);
      await pumpStats(tester, full, times, size: c.size, catalogue: _real);
      await expectNoOverflow(tester);
      await resetApp(tester);
      await pumpStats(tester, const PlayerStats(), const {}, size: c.size, catalogue: _real);
      await expectNoOverflow(tester);
    });
  }
  for (final b in Brightness.values) {
    testWidgets('stats shots ${b.name}', skip: !shotsEnabled, (tester) async {
      await pumpStats(tester, full, times, brightness: b, catalogue: _real, size: const Size(390, 1650));
      await maybeShot(tester, 'stats_${b.name}');
      await resetApp(tester);
      await pumpStats(tester, const PlayerStats(), const {}, brightness: b, catalogue: _real);
      await maybeShot(tester, 'empty_stats_${b.name}');
    });
  }
}
