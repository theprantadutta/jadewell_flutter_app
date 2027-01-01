import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/progress.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_service.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/entitlement_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/ui/screens/home/home_screen.dart';
import 'package:jadewell_flutter_app/ui/theme/jw_theme.dart';
import 'package:jadewell_flutter_app/ui/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../iap/fakes.dart' show FakePurchaseService;
import '../../ui/golden_helpers.dart' show loadJwFonts;
import 'screen_harness.dart';

GameResult _clear(String id, int ms, int stars) => GameResult(
  layoutId: id,
  seed: 1,
  generatorVersion: 1,
  outcome: GameOutcome.cleared,
  timeMs: ms,
  stars: stars,
  hintsUsed: 0,
  undos: 0,
  shufflesUsed: 0,
  tilesMatched: 4,
  longestStreak: 1,
  playedAt: DateTime(2026, 11, 15),
);

Future<(RecordingAnalytics, InstantAdService, MemoryProgressRepository)> _pump(
  WidgetTester tester, {
  required Future<void> Function(MemoryProgressRepository) seed,
  Size size = const Size(390, 844),
  bool plus = false,
  bool collection = false,
  DailyStatus daily = const DailyStatus(date: '2026-11-15', layoutId: 'lotus', seed: 7),
}) async {
  final repo = MemoryProgressRepository();
  await seed(repo);
  final analytics = RecordingAnalytics();
  final ads = InstantAdService(plus: plus);
  await pumpScreen(
    tester,
    initial: '/home',
    size: size,
    screens: {'/home': (_) => HomeScreen(collection: collection)},
    overrides: [
      catalogueRepositoryProvider.overrideWithValue(FakeCatalogueRepository(testCatalogue())),
      progressRepositoryProvider.overrideWithValue(repo),
      dailyProvider.overrideWith((ref) => Stream.value(daily)),
      analyticsProvider.overrideWithValue(analytics),
      adServiceProvider.overrideWithValue(ads),
      purchaseServiceProvider.overrideWithValue(FakePurchaseService()),
    ],
  );
  await tester.pumpAndSettle();
  return (analytics, ads, repo);
}

Future<void> _scrollTo(WidgetTester tester, Finder f) =>
    tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);

void main() {
  setUpAll(loadJwFonts);

  Finder inCard(String id, Finder f) => find.descendant(of: find.byKey(ValueKey('layout-card-$id')), matching: f);

  Future<void> openChapter(WidgetTester tester, String name) async {
    await tester.tap(find.text(name).first);
    await tester.pumpAndSettle();
  }

  testWidgets('home: the next board first, then the daily and every chapter', (tester) async {
    await _pump(tester, seed: (repo) => repo.recordResult(_clear('pyramid', 228000, 2)));
    // The first open board not cleared yet.
    expect(find.text('Turtle'), findsOneWidget);
    expect(find.text('Daily puzzle'), findsOneWidget);
    expect(find.textContaining('Lotus · Ends in'), findsOneWidget);
    for (final c in ['classics', 'creatures', 'wonders']) {
      expect(find.byKey(ValueKey('chapter-card-$c')), findsOneWidget);
    }
    expect(find.text('1 / 4'), findsOneWidget);
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    expect(find.text('route:/game/turtle'), findsOneWidget);
  });

  for (final width in [360.0, 390.0]) {
    testWidgets('the countdown never changes the height of its row at $width', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<Size> row(String time, {String name = 'Lotus'}) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildJwThemeData(Brightness.light),
            home: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: JwListRow(
                  title: 'Daily puzzle',
                  leading: const JwDisc(icon: JwIcons.check),
                  subtitle: '$name · Ends in $time',
                  subtitleOneLine: true,
                  subtitleShort: 'Ends in $time',
                  trailing: const SizedBox(width: 40),
                  chevron: true,
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        return tester.getSize(find.byType(JwListRow));
      }

      final short = await row('0:00:01');
      expect(await row('23:58:58'), short);
      expect(await row('23:58:58', name: 'A very long board name here'), short);
      expect(find.text('Ends in 23:58:58'), findsOneWidget);
    });
  }

  testWidgets('home: the daily card opens the daily', (tester) async {
    await _pump(tester, seed: (repo) => repo.recordResult(_clear('pyramid', 228000, 2)));
    await tester.tap(find.byKey(const ValueKey('home-daily')));
    await tester.pumpAndSettle();
    expect(find.text('route:/daily'), findsOneWidget);
  });

  testWidgets('home: a cleared daily says so, with the time to the next one', (tester) async {
    await _pump(
      tester,
      seed: (repo) => repo.recordResult(_clear('pyramid', 228000, 2)),
      daily: const DailyStatus(
        date: '2026-11-15',
        layoutId: 'lotus',
        seed: 7,
        firstClearMs: 191000,
        firstClearStars: 3,
        streak: 5,
      ),
    );
    expect(find.textContaining('3:11 · next in'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('home: an unfinished board is resumed before a new one', (tester) async {
    await _pump(
      tester,
      seed: (repo) async {
        await repo.recordResult(_clear('pyramid', 228000, 2));
        await repo.saveGame('bridge', stateJson: const {}, elapsedMs: 1000, fractionCleared: 0.4);
      },
    );
    expect(find.text('Bridge'), findsOneWidget);
    expect(find.textContaining('40% · '), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();
    expect(find.text('route:/game/bridge'), findsOneWidget);
  });

  testWidgets('home: a chapter card opens the collection on that chapter', (tester) async {
    await _pump(tester, seed: (repo) => repo.recordResult(_clear('pyramid', 228000, 2)));
    await tester.tap(find.byKey(const ValueKey('chapter-card-wonders')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('locked-chapter-wonders')), findsOneWidget);
  });

  testWidgets('cleared, resume, new and locked card states', (tester) async {
    await _pump(
      tester,
      collection: true,
      seed: (repo) async {
        await repo.recordResult(_clear('pyramid', 228000, 2));
        await repo.saveGame('turtle', stateJson: const {}, elapsedMs: 1000, fractionCleared: 0.4);
      },
    );
    // Boards and stars of the chapter in progress.
    expect(find.text('1 / 4'), findsOneWidget);
    expect(find.text('2 / 12'), findsOneWidget);
    expect(inCard('pyramid', find.text('Best 3:48')), findsOneWidget);
    expect(tester.widget<StarRow>(inCard('pyramid', find.byType(StarRow))).earned, 2);
    expect(inCard('turtle', find.byType(JwProgressTrack)), findsOneWidget);
    expect(inCard('turtle', find.text('40%')), findsOneWidget);
    await _scrollTo(tester, find.byKey(const ValueKey('layout-card-bridge')));
    expect(inCard('bridge', find.text('New')), findsOneWidget);

    // Creatures need 2 Classics clears; 1 cleared → 1 more. The page's main
    // button leads there.
    await _scrollTo(tester, find.text('Explore Creatures'));
    await tester.tap(find.text('Explore Creatures'));
    await tester.pumpAndSettle();
    expect(inCard('crab', find.text('Clear 1 more Classic')), findsOneWidget);

    await openChapter(tester, 'Wonders');
    expect(find.byKey(const ValueKey('locked-chapter-wonders')), findsOneWidget);
    expect(find.text('2 layouts · unlocks at 8 clears'), findsOneWidget);
  });

  testWidgets('first run shows the start-here board', (tester) async {
    await _pump(tester, seed: (_) async {});
    expect(find.text('START HERE'), findsOneWidget);
    expect(find.text('Sprout'), findsOneWidget);
    await tester.tap(find.text('Play first board'));
    await tester.pumpAndSettle();
    expect(find.text('route:/game/sprout'), findsOneWidget);
  });

  testWidgets('an unfinished starter board keeps the start-here board', (tester) async {
    await _pump(
      tester,
      seed: (repo) => repo.saveGame('sprout', stateJson: const {}, elapsedMs: 1000, fractionCleared: 0.2),
    );
    expect(find.text('START HERE'), findsOneWidget);
    expect(find.text('Sprout'), findsOneWidget);
  });

  testWidgets('after the starter board: the daily, and a Warm-up row in the collection', (tester) async {
    await _pump(tester, seed: (repo) => repo.recordResult(_clear('sprout', 52000, 3)));
    expect(find.text('START HERE'), findsNothing);
    expect(find.byKey(const ValueKey('home-daily')), findsOneWidget);
    await tester.tap(find.text('All layouts'));
    await tester.pumpAndSettle();
    // The starter counts towards no chapter and no star total.
    expect(find.text('0 / 4'), findsOneWidget);
    expect(find.text('0 / 12'), findsOneWidget);
    final row = find.byKey(const ValueKey('warmup-row'));
    await _scrollTo(tester, row);
    expect(find.descendant(of: row, matching: find.text('Warm-up')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('Sprout · Best 0:52')), findsOneWidget);
    expect(tester.widget<StarRow>(find.descendant(of: row, matching: find.byType(StarRow))).earned, 3);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('route:/game/sprout'), findsOneWidget);
  });

  testWidgets('layout lock within an open chapter names the first layout', (tester) async {
    await _pump(
      tester,
      collection: true,
      seed: (repo) async {
        await repo.recordResult(_clear('pyramid', 200000, 3));
        await repo.recordResult(_clear('turtle', 300000, 1));
      },
    );
    await openChapter(tester, 'Creatures');
    expect(inCard('dragon', find.text('Clear Crab first')), findsOneWidget);
    expect(inCard('crab', find.text('New')), findsOneWidget);
  });

  testWidgets('open card pushes the game route', (tester) async {
    await _pump(tester, seed: (repo) => repo.recordResult(_clear('pyramid', 1000, 1)), collection: true);
    final card = find.byKey(const ValueKey('layout-card-turtle'));
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('route:/game/turtle'), findsOneWidget);
  });

  testWidgets('a layout in a locked chapter unlocks with a rewarded ad', (tester) async {
    final (analytics, ads, repo) = await _pump(tester, seed: (_) async {}, collection: true);
    await openChapter(tester, 'Wonders');
    final spiral = find.byKey(const ValueKey('layout-card-spiral'));
    await tester.tap(spiral);
    await tester.pumpAndSettle();
    expect(find.text('Unlock Spiral now?'), findsOneWidget);
    await tester.tap(find.text('Watch video'));
    await tester.pumpAndSettle();

    expect(ads.shown, [RewardedPlacement.unlockLayout]);
    expect(analytics.events.where((e) => e.$1 == AnalyticsEvents.layoutUnlockAd).single.$2, {'layout_id': 'spiral'});
    final progress = await repo.watchAll().first;
    expect(progress['spiral']!.adUnlocked, isTrue);
    // Spiral is open and new.
    expect(inCard('spiral', find.text('New')), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(
      [
        for (final e in analytics.events)
          if (e.$1 == AnalyticsEvents.rewardOffer) e.$2['result'],
      ],
      ['shown', 'accepted'],
    );
    expect(analytics.events.firstWhere((e) => e.$1 == AnalyticsEvents.rewardOffer).$2, {
      'layout_id': 'spiral',
      'kind': 'unlock',
      'result': 'shown',
    });
  });

  testWidgets('unlock sheet: Not now is declined; Get Plus leads to the store', (tester) async {
    final (analytics, ads, _) = await _pump(tester, seed: (_) async {}, collection: true);
    await openChapter(tester, 'Wonders');
    final spiral = find.byKey(const ValueKey('layout-card-spiral'));
    await tester.tap(spiral);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(ads.shown, isEmpty);
    expect(
      [
        for (final e in analytics.events)
          if (e.$1 == AnalyticsEvents.rewardOffer) e.$2['result'],
      ],
      ['shown', 'declined'],
    );

    await tester.tap(spiral);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get Plus · no videos'));
    await tester.pumpAndSettle();
    expect(find.text('route:/store?source=unlock_sheet'), findsOneWidget);
  });

  testWidgets('Plus: the unlock sheet unlocks without a video, logged as plus', (tester) async {
    final (analytics, ads, repo) = await _pump(tester, seed: (_) async {}, plus: true, collection: true);
    await openChapter(tester, 'Wonders');
    final spiral = find.byKey(const ValueKey('layout-card-spiral'));
    await tester.tap(spiral);
    await tester.pumpAndSettle();
    expect(find.text('Watch video'), findsNothing);
    expect(find.text('Get Plus · no videos'), findsNothing);
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect((await repo.watchAll().first)['spiral']!.adUnlocked, isTrue);
    expect(
      [
        for (final e in analytics.events)
          if (e.$1 == AnalyticsEvents.rewardOffer) e.$2['result'],
      ],
      ['shown', 'plus'],
    );
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('wide tablets show a chapter in one row of four, never three', (tester) async {
    await _pump(tester, seed: (_) async {}, size: const Size(800, 1280), collection: true);
    double y(String id) => tester.getTopLeft(find.byKey(ValueKey('layout-card-$id'))).dy;
    expect(y('turtle'), y('pyramid'));
    expect(y('fortress'), y('pyramid'));
    expect(y('bridge'), y('pyramid'));
  });
}
