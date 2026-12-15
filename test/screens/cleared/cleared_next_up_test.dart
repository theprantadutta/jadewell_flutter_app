import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/progress.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/data/repositories/repositories.dart';
import 'package:jadewell_flutter_app/engine/engine.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_activity.dart';
import 'package:jadewell_flutter_app/platform/store_listing/store_listing_service.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_view_state.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/state/reminder_controller.dart';
import 'package:jadewell_flutter_app/state/store_listing_controller.dart';
import 'package:jadewell_flutter_app/ui/components/components.dart';
import 'package:jadewell_flutter_app/ui/screens/cleared/cleared_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../state/fake_notifications.dart';
import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../home/screen_harness.dart';

/// The cleared screen's ad safety (taps held around the interstitial), the
/// early Next button, the "Next up" strip and the reminder primer.

ClearedResult _result(String id, {bool daily = false}) => ClearedResult(
      layoutId: id,
      layoutName: id == 'sprout' ? 'Sprout' : 'Turtle',
      chapterId: id == 'sprout' ? 'warmup' : 'classics',
      chapterName: id == 'sprout' ? 'Warm-up' : 'Classics',
      tileCount: 144,
      isDaily: daily,
      stats: const ClearStats(
        elapsedMs: 300000,
        hintsUsed: 0,
        shufflesUsed: 0,
        rewardedShuffles: 0,
        undos: 0,
        longestStreak: 4,
        tilesMatched: 144,
        parMs: 420000,
        stars: 3,
      ),
      stars: 3,
      isNewBest: true,
      previousBestMs: null,
      firstClear: true,
    );

class _Fixed extends LastClearedController {
  _Fixed(this.r);
  final ClearedResult r;
  @override
  ClearedResult? build() => r;
}

class _NoReview extends ReviewPrompter {
  _NoReview(SharedPreferences prefs)
      : super(store: const NoOpStoreListing(), prefs: () => prefs, stats: () async => const PlayerStats());
  @override
  Future<bool> maybeAskAfterClear({required int stars}) async => false;
}

class _Stats implements StatsRepository {
  _Stats(this.cleared);
  final int cleared;
  @override
  Stream<PlayerStats> watch() => Stream.value(PlayerStats(gamesPlayed: cleared, boardsCleared: cleared));
}

GameResult _clear(String id) => GameResult(
      layoutId: id,
      seed: 1,
      generatorVersion: 1,
      outcome: GameOutcome.cleared,
      timeMs: 60000,
      stars: 3,
      hintsUsed: 0,
      undos: 0,
      shufflesUsed: 0,
      tilesMatched: 4,
      longestStreak: 1,
      playedAt: DateTime(2026, 12, 15),
    );

const _primer = 'Never miss a daily board';

void main() {
  setUpAll(loadJwFonts);
  tearDown(AdActivity.instance.reset);

  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    String id = 'turtle',
    Size size = const Size(390, 844),
    double textScale = 1,
    Brightness brightness = Brightness.light,
    DailyStatus? daily = const DailyStatus(date: '2026-12-15', layoutId: 'lotus', seed: 7, streak: 5),
    bool notificationsAllowed = true,
    int boardsCleared = 2,
  }) async {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repo = MemoryProgressRepository();
    await repo.recordResult(_clear('pyramid')); // Creatures needs 2 Classics: 1 more
    await pumpScreen(
      tester,
      initial: '/cleared/$id',
      size: size,
      brightness: brightness,
      screens: {'/cleared/$id': (_) => ClearedScreen(layoutId: id)},
      overrides: [
        catalogueRepositoryProvider.overrideWithValue(FakeCatalogueRepository(testCatalogue())),
        progressRepositoryProvider.overrideWithValue(repo),
        statsRepositoryProvider.overrideWithValue(_Stats(boardsCleared)),
        if (daily != null) dailyProvider.overrideWith((ref) => Stream.value(daily)),
        adServiceProvider.overrideWithValue(InstantAdService(reward: false)),
        analyticsProvider.overrideWithValue(RecordingAnalytics()),
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationServiceProvider.overrideWithValue(FakeNotifications(permitted: notificationsAllowed)),
        reviewPrompterProvider.overrideWithValue(_NoReview(prefs)),
        lastClearedProvider.overrideWith(() => _Fixed(_result(id))),
      ],
    );
    await tester.pump();
    return ProviderScope.containerOf(tester.element(find.byType(ClearedScreen)));
  }

  Future<void> run(WidgetTester tester, int ms) async {
    for (var t = 0; t < ms; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Finder next() => find.textContaining('Next:');

  group('Next button', () {
    testWidgets('takes taps at ~1.6 s when no interstitial is due', (tester) async {
      await pump(tester);
      await run(tester, 1700);
      await tester.tap(next());
      await tester.pumpAndSettle();
      expect(find.text('route:/game/fortress'), findsOneWidget);
    });

    testWidgets('an interstitial holds every tap until 700 ms after it closes', (tester) async {
      AdActivity.instance.imminent(); // decided at the clear; the screen comes up under it
      await pump(tester);
      await run(tester, 600);
      AdActivity.instance.showing();
      await run(tester, 2000);
      await tester.tap(next(), warnIfMissed: false);
      await tester.pump();
      expect(find.text('route:/game/fortress'), findsNothing);
      AdActivity.instance.dismissed();
      await run(tester, 600);
      await tester.tap(next(), warnIfMissed: false);
      await tester.pump();
      expect(find.text('route:/game/fortress'), findsNothing);
      await run(tester, 150);
      await tester.tap(next());
      await tester.pumpAndSettle();
      expect(find.text('route:/game/fortress'), findsOneWidget);
    });
  });

  group('Next up strip', () {
    testWidgets('next unlock, today\'s daily (opens it) and the streak', (tester) async {
      await pump(tester);
      await run(tester, 3600);
      expect(find.text('Clear 1 more Classic to open Creatures'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('day streak'), findsOneWidget);
      await tester.tap(find.text("Today's daily"));
      await tester.pumpAndSettle();
      expect(find.text('route:/daily'), findsOneWidget);
    });

    testWidgets('daily done: a plain chip', (tester) async {
      await pump(
        tester,
        daily: const DailyStatus(date: '2026-12-15', layoutId: 'lotus', seed: 7, streak: 6, firstClearMs: 90000),
      );
      await run(tester, 3600);
      expect(find.text('Daily done'), findsOneWidget);
      expect(find.text("Today's daily"), findsNothing);
      expect(find.text('6'), findsOneWidget);
    });

    // Phone, narrow phone and tablet (Tab A9), 100 % and 130 % text, both
    // themes: no overflow anywhere in the beat sheet.
    for (final size in const [Size(360, 780), Size(390, 844), Size(600, 1005)]) {
      for (final scale in const [1.0, 1.3]) {
        for (final b in Brightness.values) {
          testWidgets('fits ${size.width.toInt()}x${size.height.toInt()} @$scale ${b.name}', (tester) async {
            await pump(tester, size: size, textScale: scale, brightness: b);
            await run(tester, 4300);
            expect(find.text('Clear 1 more Classic to open Creatures'), findsOneWidget);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    testWidgets('Next stays above the fold on a 390 x 844 phone with system bars', (tester) async {
      tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
      await pump(tester);
      await run(tester, 4300);
      final button = tester.getRect(find.ancestor(of: next(), matching: find.byType(PrimaryButton)).first);
      expect(button.bottom, lessThanOrEqualTo(844 - 34));
    });
  });

  group('reminder primer', () {
    testWidgets('after the first non-starter clear, instead of the head-start offer', (tester) async {
      await pump(tester, notificationsAllowed: false, boardsCleared: 1);
      await run(tester, 5500);
      expect(find.text(_primer), findsOneWidget);
      expect(find.text('Head start'), findsNothing);
    });

    testWidgets('never after the starter board alone', (tester) async {
      await pump(tester, id: 'sprout', notificationsAllowed: false, boardsCleared: 1);
      await run(tester, 5500);
      expect(find.text(_primer), findsNothing);
    });

    testWidgets('after the starter board when it is the 2nd lifetime clear', (tester) async {
      await pump(tester, id: 'sprout', notificationsAllowed: false, boardsCleared: 2);
      await run(tester, 5500);
      expect(find.text(_primer), findsOneWidget);
    });

    testWidgets('never in a visit with an interstitial', (tester) async {
      final container = await pump(tester, notificationsAllowed: false);
      container.read(clearInterstitialShownProvider.notifier).set(true);
      await run(tester, 5500);
      expect(find.text(_primer), findsNothing);
    });

    testWidgets('once per session', (tester) async {
      final container = await pump(tester, notificationsAllowed: false);
      await run(tester, 5500);
      expect(find.text(_primer), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(await container.read(reminderControllerProvider).homePromptAttempt(), isNull);
    });
  });
}
