import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/catalogue.dart';
import 'package:jadewell_flutter_app/data/models/progress.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/data/repositories/repositories.dart' show kDailySaveKey;
import 'package:jadewell_flutter_app/engine/engine.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_service.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/platform/crash/crash_reporter.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_clock.dart';
import 'package:jadewell_flutter_app/state/game/game_controller.dart';
import 'package:jadewell_flutter_app/state/game/game_launch.dart';
import 'package:jadewell_flutter_app/state/game/game_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_view_state.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecordingAnalytics implements AnalyticsService {
  final List<(String, Map<String, Object>)> events = [];

  List<Map<String, Object>> named(String name) => [
    for (final e in events)
      if (e.$1 == name) e.$2,
  ];

  @override
  Future<void> log(String event, [Map<String, Object> params = const {}]) async => events.add((event, params));

  @override
  Future<void> screen(String name) async {}
  @override
  Future<void> setUserProperty(String name, String? value) async => userProperties[name] = value;
  final userProperties = <String, String?>{};
}

class RecordingCrash implements CrashReporter {
  final nonFatals = <String>[];
  final keys = <String, Object>{};
  @override
  void recordNonFatal(Object error, StackTrace? stack, {required String reason, Map<String, Object>? keys}) =>
      nonFatals.add(reason);
  @override
  void log(String message) {}
  @override
  void setKey(String key, Object value) => keys[key] = value;
  @override
  void setUserId(String id) {}
}

class TestAds implements AdService {
  bool reward = true;

  /// What a request answers while [reward] is false.
  RewardResult failure = RewardResult.unavailable;
  int rewardedCalls = 0;
  final List<RewardedPlacement> placements = [];
  int clearedCalls = 0;

  @override
  bool adsRemoved = false;

  @override
  bool plus = false;

  @override
  Future<void> init() async {}
  @override
  void setAdsRemoved(bool removed) {}
  @override
  void setPlus(bool plus) => this.plus = plus;
  @override
  bool get privacyOptionsRequired => false;
  @override
  Future<bool> showPrivacyOptions() async => true;
  @override
  void onBoardStarted() {}
  @override
  bool isRewardedReady(RewardedPlacement placement) => true;

  @override
  RewardResult? boardHelpLimit;

  @override
  Future<RewardResult> showRewarded(RewardedPlacement placement) async {
    rewardedCalls++;
    placements.add(placement);
    return reward ? RewardResult.earned : failure;
  }

  @override
  Future<RewardResult> showRewardedInterstitial(RewardedInterstitialPlacement placement) async =>
      reward ? RewardResult.earned : failure;

  @override
  Future<bool> onBoardCleared({required bool isDaily}) async {
    clearedCalls++;
    return false;
  }
}

LayoutInfo info(Layout layout, {String chapter = 'classics', int parMs = 60000}) => LayoutInfo(
  id: layout.id,
  name: layout.id,
  chapterId: chapter,
  order: 1,
  difficulty: 'easy',
  parMs: parMs,
  layout: layout,
);

/// Two tiles side by side: one move clears it.
final pairLayout = Layout.fromPositions('pair', const [Position(0, 0, 0), Position(2, 0, 0)]);

/// Two stacks of two. With [deadlockFaces] neither top matches: deadlock.
final stacksLayout = Layout.fromPositions('stacks', const [
  Position(0, 0, 0),
  Position(4, 0, 0),
  Position(0, 0, 1),
  Position(4, 0, 1),
]);

/// Canonical order: 0 = bottom-left, 1 = bottom-right, 2 = top-left, 3 = top-right.
/// Tops show faces 0 and 1 (no match); each matches the bottom of the other stack.
final deadlockFaces = Int8List.fromList([1, 0, 0, 1]);

final turtleLayout = Layout.parse(File('assets/layouts/turtle.json').readAsStringSync());

/// The real starter board (40 tiles).
final sproutLayout = Layout.parse(File('assets/layouts/sprout.json').readAsStringSync());

GameState stateWithFaces(Layout layout, Int8List faces, {int seed = 1}) => GameState(
  layout: layout,
  seed: seed,
  options: DealerOptions.production,
  faces: faces,
  removed: TileSet.empty(layout.length),
  selected: null,
  history: const [],
  moveLog: const [],
  hintsUsed: 0,
  freeHintsLeft: kFreeHintsPerBoard,
  shufflesUsed: 0,
  freeShufflesLeft: kFreeShufflesPerBoard,
  rewardedShuffles: 0,
  shuffleCount: 0,
  undos: 0,
  currentStreak: 0,
  longestStreak: 0,
  lastElapsedMs: 0,
  parMs: 60000,
);

class Harness {
  Harness({this.daily, this.prefs, this.installDate}) {
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        catalogueProvider.overrideWith(
          (ref) async => Catalogue(
            chapters: [
              ChapterInfo(
                id: 'classics',
                name: 'Classics',
                order: 1,
                unlock: const UnlockAlways(),
                layoutIds: const ['pair', 'stacks', 'turtle'],
              ),
            ],
            layouts: {
              'pair': info(pairLayout, parMs: 10000),
              'stacks': info(stacksLayout),
              'turtle': info(turtleLayout, parMs: 360000),
              'sprout': info(sproutLayout, chapter: 'warmup', parMs: 75000),
            },
            dailyPool: const ['pair'],
            starter: const ChapterInfo(
              id: 'warmup',
              name: 'Warm-up',
              order: 0,
              unlock: UnlockAlways(),
              layoutIds: ['sprout'],
            ),
          ),
        ),
        if (daily != null) dailyProvider.overrideWith((ref) => Stream.value(daily!)),
        if (prefs != null) sharedPreferencesProvider.overrideWithValue(prefs!),
        progressRepositoryProvider.overrideWithValue(repo),
        statsRepositoryProvider.overrideWithValue(repo),
        analyticsProvider.overrideWithValue(analytics),
        crashReporterProvider.overrideWithValue(crash),
        installDateProvider.overrideWithValue(installDate),
        adServiceProvider.overrideWithValue(ads),
        gameClockFactoryProvider.overrideWithValue(() => clock),
        gameSeedSourceProvider.overrideWithValue(() => 42),
        gameDealerProvider.overrideWithValue((layout, seed, parMs) async => GameState.newGame(layout, seed, parMs: parMs)),
      ],
    );
  }

  final DailyStatus? daily;
  final SharedPreferences? prefs;
  final DateTime? installDate;
  final crash = RecordingCrash();
  late final ProviderContainer container;
  final repo = MemoryProgressRepository();
  final analytics = RecordingAnalytics();
  final ads = TestAds();
  final clock = FakeGameClock();

  Future<GameController> open(GameLaunch launch) async {
    container.listen(gameControllerProvider(launch), (_, _) {});
    final c = container.read(gameControllerProvider(launch).notifier);
    for (var i = 0; i < 100 && container.read(gameControllerProvider(launch)).phase == GamePhase.loading; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    return c;
  }

  GameViewState state(GameLaunch launch) => container.read(gameControllerProvider(launch));

  void dispose() => container.dispose();
}

/// Taps the first available matching pair.
void playMove(GameController c, GameViewState s) {
  final (a, b) = s.game!.availableMoves.first;
  c
    ..tap(a)
    ..tap(b);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('loading', () {
    test('deals a new board, starts the clock and logs layout_start', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      await h.open(launch);
      final s = h.state(launch);
      expect(s.phase, GamePhase.playing);
      expect(s.game!.seed, 42);
      expect(s.tilesLeft, 144);
      expect(s.chapterName, 'Classics');
      expect(s.resumed, isFalse);
      expect(h.clock.isRunning, isTrue);
      final start = h.analytics.named(AnalyticsEvents.layoutStart).single;
      expect(start['layout_id'], 'turtle');
      expect(start['tiles'], 144);
      expect(start['lifetime_clears'], 0);
    });

    test('resumes the saved board with its elapsed time', () async {
      final h = Harness();
      addTearDown(h.dispose);
      var saved = GameState.newGame(turtleLayout, 7, parMs: 360000);
      final (a, b) = saved.availableMoves.first;
      saved = match(saved, a, b, elapsedMs: 9000).$1;
      await h.repo.saveGame('turtle', stateJson: saved.toJson(), elapsedMs: 12345, fractionCleared: 2 / 144);

      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      final s = h.state(launch);
      expect(s.resumed, isTrue);
      expect(s.game!.seed, 7);
      expect(s.tilesLeft, 142);
      expect(c.elapsedMs, 12345);
      expect(h.analytics.named(AnalyticsEvents.layoutStart).single['resumed'], 1);
    });

    test('a head-start bonus adds free hints to the next board once', () async {
      final h = Harness();
      addTearDown(h.dispose);
      h.container.read(headStartBonusProvider.notifier).grant(kHeadStartHints);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      expect(h.state(launch).freeHintsLeft, kFreeHintsPerBoard + kHeadStartHints);
      playMove(c, h.state(launch));
      expect(h.container.read(headStartBonusProvider), 0);
    });

    test('a head-start bonus survives leaving an untouched board, a restart and an app restart', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final h = Harness(prefs: prefs);
      h.container.read(headStartBonusProvider.notifier).grant(kHeadStartHints);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      await c.quit();
      expect(h.container.read(headStartBonusProvider), kHeadStartHints, reason: 'no move was made');
      h.dispose();

      final next = Harness(prefs: prefs);
      addTearDown(next.dispose);
      final c2 = await next.open(launch);
      expect(next.state(launch).freeHintsLeft, kFreeHintsPerBoard + kHeadStartHints);
      playMove(c2, next.state(launch));
      expect(next.container.read(headStartBonusProvider), 0);
      await c2.restart();
      expect(next.state(launch).freeHintsLeft, kFreeHintsPerBoard + kHeadStartHints);
    });

    test('the daily and the same layout in the collection keep separate saves', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const daily = GameLaunch.daily();
      final c = await h.open(daily);
      final id = h.state(daily).info!.id;
      await h.repo.saveGame(id, stateJson: const {'mine': true}, elapsedMs: 5, fractionCleared: 0.5);
      c.useHint(); // a move worth saving that doesn't clear the board
      await c.quit();
      expect((await h.repo.loadSavedGame(id))!.stateJson, {'mine': true});
      expect(await h.repo.loadSavedGame(kDailySaveKey), isNotNull);
    });
  });

  group('coming back to the app', () {
    for (final open in const [true, false]) {
      test('dialog open=$open: the board ${open ? 'plays on, so its buttons work' : 'waits on the pause card'}', () async {
        final h = Harness();
        addTearDown(h.dispose);
        const launch = GameLaunch.layout('turtle');
        final c = await h.open(launch);
        c
          ..dialogOpen = open
          ..handleLifecycle(AppLifecycleState.paused);
        expect(h.state(launch).pauseReason, PauseReason.background);
        c.handleLifecycle(AppLifecycleState.resumed);
        expect(h.state(launch).paused, !open);
        expect(c.shuffleWithCredit(), open);
      });
    }

    test('a board the player paused stays paused', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      c
        ..pause()
        ..dialogOpen = true
        ..handleLifecycle(AppLifecycleState.paused)
        ..handleLifecycle(AppLifecycleState.resumed);
      expect(h.state(launch).pauseReason, PauseReason.user);
    });
  });

  group('hint again', () {
    test('without a move it shows the same pair and costs nothing; after a move or undo it is a new hint', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      c.useHint();
      final first = h.state(launch).hint;
      expect(c.useHint(), HintAvailability.free);
      expect(h.state(launch).hint, first);
      expect(h.state(launch).game!.hintsUsed, 1);
      expect(h.state(launch).freeHintsLeft, kFreeHintsPerBoard - 1);
      playMove(c, h.state(launch));
      c.useHint();
      expect(h.state(launch).game!.hintsUsed, 2);
    });
  });

  group('hints', () {
    test('three free hints, then the rewarded video grants one only when it rewards', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);

      for (var i = 0; i < kFreeHintsPerBoard; i++) {
        expect(c.useHint(), HintAvailability.free);
        expect(h.state(launch).hint, isNotNull);
        playMove(c, h.state(launch)); // each hint points at a new pair
      }
      expect(h.state(launch).freeHintsLeft, 0);
      expect(c.useHint(), HintAvailability.needsReward);
      expect(h.ads.rewardedCalls, 0);

      h.ads.reward = false;
      expect(await c.watchAdForHint(), RewardResult.unavailable);
      expect(h.state(launch).game!.hintsUsed, 3);

      h.ads.reward = true;
      final events = <GameEvent>[];
      final sub = c.events.listen(events.add);
      addTearDown(sub.cancel);
      expect(await c.watchAdForHint(), RewardResult.earned);
      expect(events.whereType<HintShown>(), hasLength(1));
      expect(h.state(launch).game!.hintsUsed, 4);
      expect(h.ads.placements, [RewardedPlacement.hint, RewardedPlacement.hint]);
      expect(h.analytics.named(AnalyticsEvents.hintUsed).last['kind'], 'rewarded');
    });

    test('Plus: the extra hint comes without a video, same rules, logged as plus', () async {
      final h = Harness();
      addTearDown(h.dispose);
      h.ads.plus = true;
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      for (var i = 0; i < kFreeHintsPerBoard; i++) {
        c.useHint();
        playMove(c, h.state(launch));
      }
      expect(c.useHint(), HintAvailability.needsReward, reason: 'the free ones run out exactly as without Plus');
      expect(await c.watchAdForHint(), RewardResult.earned);
      expect(h.state(launch).game!.hintsUsed, kFreeHintsPerBoard + 1);
      expect(h.analytics.named(AnalyticsEvents.hintUsed).last['kind'], 'plus');

      // The ad service enforces the per-board cap: a refusal grants nothing.
      h.ads.reward = false;
      playMove(c, h.state(launch));
      expect(await c.watchAdForHint(), RewardResult.unavailable);
      expect(h.state(launch).game!.hintsUsed, kFreeHintsPerBoard + 1);
    });

    test('never offers the video on a deadlock: the free shuffle instead', () async {
      final h = Harness();
      addTearDown(h.dispose);
      final dead = stateWithFaces(stacksLayout, deadlockFaces).copyWith(
        freeHintsLeft: 0,
        moveLog: const [LogHint(HintKind.credit)],
      );
      expect(dead.isDeadlocked, isTrue);
      await h.repo.saveGame('stacks', stateJson: dead.toJson(), elapsedMs: 1000, fractionCleared: 0);

      const launch = GameLaunch.layout('stacks');
      final c = await h.open(launch);
      expect(h.state(launch).deadlocked, isTrue);
      expect(h.analytics.named(AnalyticsEvents.deadlockShown), hasLength(1));
      expect(c.useHint(), HintAvailability.noMoves);
      expect(await c.watchAdForHint(), RewardResult.unavailable);
      expect(h.ads.rewardedCalls, 0);

      expect(h.state(launch).shuffleAvailability, ShuffleAvailability.deadlockFree);
      expect(c.shuffleFromDeadlock(), isTrue);
      final s = h.state(launch);
      expect(s.deadlocked, isFalse);
      expect(s.game!.rewardedShuffles, 0);
      expect(s.freeShufflesLeft, kFreeShufflesPerBoard);
      expect(h.analytics.named(AnalyticsEvents.shuffleUsed).single['kind'], 'deadlock');
    });

    test('a hint clears on the next tap', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      c.useHint();
      final (a, _) = h.state(launch).hint!;
      c.tap(a);
      expect(h.state(launch).hint, isNull);
    });
  });

  group('shuffles', () {
    test('two free credits, then a rewarded shuffle that costs the third star', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);

      expect(h.state(launch).shuffleAvailability, ShuffleAvailability.free);
      expect(c.shuffleWithCredit(), isTrue);
      expect(c.shuffleWithCredit(), isTrue);
      expect(h.state(launch).freeShufflesLeft, 0);
      expect(h.state(launch).shuffleAvailability, ShuffleAvailability.needsReward);
      expect(c.shuffleWithCredit(), isFalse);

      h.ads.reward = false;
      expect(await c.watchAdForShuffle(), RewardResult.unavailable);
      expect(h.state(launch).game!.shufflesUsed, 2);

      h.ads.reward = true;
      expect(await c.watchAdForShuffle(), RewardResult.earned);
      final g = h.state(launch).game!;
      expect(g.shufflesUsed, 3);
      expect(g.rewardedShuffles, 1);
      expect(h.ads.placements.last, RewardedPlacement.shuffle);
      expect(h.analytics.named(AnalyticsEvents.shuffleUsed).map((e) => e['kind']), ['free', 'free', 'rewarded']);
    });

    test('Plus: the extra shuffle is the same rewarded shuffle, without a video', () async {
      final h = Harness();
      addTearDown(h.dispose);
      h.ads.plus = true;
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      c
        ..shuffleWithCredit()
        ..shuffleWithCredit();
      expect(h.state(launch).shuffleAvailability, ShuffleAvailability.needsReward);
      expect(await c.watchAdForShuffle(), RewardResult.earned);
      expect(h.state(launch).game!.rewardedShuffles, 1, reason: 'costs the third star exactly like a video shuffle');
      expect(h.analytics.named(AnalyticsEvents.shuffleUsed).last['kind'], 'plus');
    });

    test('the clock is stopped while the rewarded video plays', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      c
        ..shuffleWithCredit()
        ..shuffleWithCredit();
      final future = c.watchAdForShuffle();
      expect(h.state(launch).busy, RewardBusy.shuffle);
      expect(h.clock.isRunning, isFalse);
      await future;
      expect(h.clock.isRunning, isTrue);
    });
  });

  group('clearing', () {
    test('daily clear records the result with stars, date and the move log', () async {
      const daily = DailyStatus(date: '2026-11-16', layoutId: 'pair', seed: 99);
      final h = Harness(daily: daily);
      addTearDown(h.dispose);
      const launch = GameLaunch.daily();
      final c = await h.open(launch);
      expect(h.state(launch).game!.seed, 99);
      expect(h.analytics.named(AnalyticsEvents.dailyStart), hasLength(1));

      h.clock.advance(5000);
      playMove(c, h.state(launch));
      expect(h.state(launch).phase, GamePhase.cleared);
      expect(h.clock.isRunning, isFalse);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      final r = h.repo.results.single;
      expect(r.outcome, GameOutcome.cleared);
      expect(r.layoutId, 'pair');
      expect(r.seed, 99);
      expect(r.timeMs, 5000);
      expect(r.stars, 3);
      expect(r.dailyDate, '2026-11-16');
      final log = decodeMoveLog(r.moveLog!);
      expect(log.single, isA<LogMatch>());
      final replayed = replay(pairLayout, 99, kGeneratorVersion, r.moveLog!);
      expect(replayed.cleared, isTrue);

      final result = h.container.read(lastClearedProvider)!;
      expect(result.stars, 3);
      expect(result.isDaily, isTrue);
      expect(result.firstClear, isTrue);
      expect(h.state(launch).result, isNotNull);
      expect(h.ads.clearedCalls, 1);
      await pumpEventQueue();
      final clearedEvent = h.analytics.named(AnalyticsEvents.boardCleared).single;
      expect(clearedEvent['stars'], 3);
      expect(clearedEvent['lifetime_clears'], 1, reason: 'counts this clear');
      expect(h.analytics.named(AnalyticsEvents.dailyComplete), hasLength(1));
      expect(await h.repo.loadSavedGame('pair'), isNull);
    });

    test('collection clear: stars from the layout par, no daily fields', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('pair');
      final c = await h.open(launch);
      for (var i = 0; i < 4; i++) {
        c.useHint();
      }
      h.clock.advance(40000);
      playMove(c, h.state(launch));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final r = h.repo.results.single;
      expect(r.dailyDate, isNull);
      expect(r.moveLog, isNull);
      expect(r.hintsUsed, 1, reason: 'the same pair again is not another hint');
      expect(r.stars, starsFor(timeMs: 40000, parMs: 10000, hintsUsed: 1, rewardedShuffles: 0));
      expect(r.stars, 2);
    });
  });

  group('lifecycle and persistence', () {
    test('backgrounding fires board_abandon, pauses, saves, and records nothing', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      h.clock.advance(3000);
      playMove(c, h.state(launch));

      c.handleLifecycle(AppLifecycleState.inactive);
      expect(h.clock.isRunning, isFalse);
      c.handleLifecycle(AppLifecycleState.paused);
      final abandon = h.analytics.named(AnalyticsEvents.boardAbandon).single;
      expect(abandon['tiles_left'], 142);
      expect(abandon['tiles'], 144);
      expect(abandon['lifetime_clears'], 0);
      expect(h.state(launch).pauseReason, PauseReason.background);
      await Future<void>.delayed(Duration.zero);
      expect(h.repo.results, isEmpty);
      final saved = await h.repo.loadSavedGame('turtle');
      expect(saved, isNotNull);
      expect(saved!.elapsedMs, 3000);

      h.clock.advance(5000);
      expect(c.elapsedMs, 3000);
      c.handleLifecycle(AppLifecycleState.resumed);
      expect(h.clock.isRunning, isFalse, reason: 'stays paused until the pause card is dismissed');
      c.resume();
      expect(h.clock.isRunning, isTrue);
    });

    test('no board_abandon once the board is cleared', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('pair');
      final c = await h.open(launch);
      playMove(c, h.state(launch));
      c.handleLifecycle(AppLifecycleState.paused);
      expect(h.analytics.named(AnalyticsEvents.boardAbandon), isEmpty);
    });

    test('moves are saved after a short debounce', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      playMove(c, h.state(launch));
      expect(await h.repo.loadSavedGame('turtle'), isNull);
      await Future<void>.delayed(kSaveDebounce + const Duration(milliseconds: 100));
      final saved = await h.repo.loadSavedGame('turtle');
      expect(saved, isNotNull);
      expect(GameState.fromJson(turtleLayout, saved!.stateJson).tilesMatched, 2);
    });

    test('pause stops the clock; quit saves, logs board_abandon and releases', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      h.clock.advance(1000);
      c.pause();
      h.clock.advance(1000);
      expect(c.elapsedMs, 1000);
      c.tap(h.state(launch).game!.freeTiles.first);
      expect(h.state(launch).game!.selected, isNull, reason: 'taps are ignored while paused');
      c.resume();
      playMove(c, h.state(launch));
      await c.quit();
      expect(h.analytics.named(AnalyticsEvents.boardAbandon).single['trigger'], 'quit');
      expect(await h.repo.loadSavedGame('turtle'), isNotNull);
    });

    test('combo counts matches at most 4 s apart', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      for (var i = 0; i < 3; i++) {
        h.clock.advance(1000);
        playMove(c, h.state(launch));
      }
      expect(h.state(launch).combo, 3);
      h.clock.advance(5000);
      playMove(c, h.state(launch));
      expect(h.state(launch).combo, 1);
    });
  });

  group('second chance', () {
    Future<(Harness, GameController)> resumedWithSpentHints({
      bool removed = false,
      bool plus = false,
      bool reward = true,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final h = Harness(prefs: await SharedPreferences.getInstance());
      h.ads
        ..adsRemoved = removed || plus
        ..plus = plus
        ..reward = reward;
      var saved = GameState.newGame(turtleLayout, 7, parMs: 360000);
      final (a, b) = saved.availableMoves.first;
      saved = match(saved, a, b, elapsedMs: 9000).$1.copyWith(freeHintsLeft: 0);
      await h.repo.saveGame('turtle', stateJson: saved.toJson(), elapsedMs: 12345, fractionCleared: 2 / 144);
      final c = await h.open(const GameLaunch.layout('turtle'));
      return (h, c);
    }

    const launch = GameLaunch.layout('turtle');

    test('offered on a resumed board with spent help; reward grants +1 hint and +1 shuffle', () async {
      final (h, c) = await resumedWithSpentHints();
      addTearDown(h.dispose);
      expect(c.canOfferSecondChance, isTrue);
      final before = h.state(launch).game!;
      expect(await c.watchSecondChance(), RewardResult.earned);
      final after = h.state(launch).game!;
      expect(after.freeHintsLeft, before.freeHintsLeft + 1);
      expect(after.freeShufflesLeft, before.freeShufflesLeft + 1);
      expect(h.analytics.named(AnalyticsEvents.secondChance), hasLength(1));
      expect(h.state(launch).busy, isNull);
    });

    test('no reward → nothing granted', () async {
      final (h, c) = await resumedWithSpentHints(reward: false);
      addTearDown(h.dispose);
      final before = h.state(launch).game!;
      expect(await c.watchSecondChance(), RewardResult.unavailable);
      expect(h.state(launch).game!.freeHintsLeft, before.freeHintsLeft);
    });

    test('once per layout per cooldown', () async {
      final (h, c) = await resumedWithSpentHints();
      addTearDown(h.dispose);
      c.markSecondChanceOffered();
      await Future<void>.delayed(Duration.zero);
      expect(c.canOfferSecondChance, isFalse);
    });

    test('never with Remove ads', () async {
      final (h, c) = await resumedWithSpentHints(removed: true);
      addTearDown(h.dispose);
      expect(c.canOfferSecondChance, isFalse);
    });

    test('Plus: offered as a free perk with the same rules, logged as plus', () async {
      final (h, c) = await resumedWithSpentHints(plus: true);
      addTearDown(h.dispose);
      expect(c.canOfferSecondChance, isTrue);
      expect(await c.watchSecondChance(), RewardResult.earned);
      expect(h.analytics.named(AnalyticsEvents.secondChance).single['kind'], 'plus');
      c.markSecondChanceOffered();
      await Future<void>.delayed(Duration.zero);
      expect(c.canOfferSecondChance, isFalse, reason: 'same cooldown');
    });

    test('not offered on a fresh board', () async {
      SharedPreferences.setMockInitialValues({});
      final h = Harness(prefs: await SharedPreferences.getInstance());
      addTearDown(h.dispose);
      final c = await h.open(launch);
      expect(c.canOfferSecondChance, isFalse);
    });
  });

  group('starter board coach', () {
    const launch = GameLaunch.layout('sprout');

    test('a new player gets the first matching pair highlighted until the first match', () async {
      final h = Harness();
      addTearDown(h.dispose);
      final c = await h.open(launch);
      final s = h.state(launch);
      expect(s.chapterName, 'Warm-up');
      final coach = s.coach!;
      expect(s.game!.availableMoves, contains(coach));
      final start = h.analytics.named(AnalyticsEvents.layoutStart).single;
      expect(start['layout_id'], 'sprout');
      expect(start['tiles'], 40);
      expect(start['lifetime_clears'], 0);

      // A tap alone keeps the coach; the first match ends it for good.
      c.tap(coach.$1);
      expect(h.state(launch).coach, coach);
      h.clock.advance(4200);
      c.tap(coach.$2);
      expect(h.state(launch).coach, isNull);
      final done = h.analytics.named(AnalyticsEvents.coachComplete).single;
      expect(done['layout_id'], 'sprout');
      expect(done['time_ms'], 4200);

      playMove(c, h.state(launch));
      expect(h.state(launch).coach, isNull);
      expect(h.analytics.named(AnalyticsEvents.coachComplete), hasLength(1));
    });

    test('a hint takes over while it shows and the coach stays for the first match', () async {
      final h = Harness();
      addTearDown(h.dispose);
      final c = await h.open(launch);
      expect(c.useHint(), HintAvailability.free);
      expect(h.state(launch).hint, isNotNull);
      expect(h.state(launch).coach, isNotNull);
    });

    test('no coach for a player who has cleared a board before', () async {
      final h = Harness();
      addTearDown(h.dispose);
      await h.repo.recordResult(
        GameResult(
          layoutId: 'turtle',
          seed: 1,
          generatorVersion: 1,
          outcome: GameOutcome.cleared,
          timeMs: 1000,
          stars: 1,
          hintsUsed: 0,
          undos: 0,
          shufflesUsed: 0,
          tilesMatched: 144,
          longestStreak: 1,
          playedAt: DateTime(2026, 11, 20),
        ),
      );
      await h.open(launch);
      expect(h.state(launch).coach, isNull);
      expect(h.analytics.named(AnalyticsEvents.layoutStart).single['lifetime_clears'], 1);
    });

    test('no coach right after a finished tutorial', () async {
      final h = Harness();
      addTearDown(h.dispose);
      h.container.read(tutorialFinishedProvider.notifier).finish();
      await h.open(launch);
      expect(h.state(launch).coach, isNull);
    });

    test('no coach on a regular board', () async {
      final h = Harness();
      addTearDown(h.dispose);
      await h.open(const GameLaunch.layout('turtle'));
      expect(h.state(const GameLaunch.layout('turtle')).coach, isNull);
    });

    test('clearing the starter logs board_cleared with its layout id and never offers a second chance', () async {
      SharedPreferences.setMockInitialValues({});
      final h = Harness(prefs: await SharedPreferences.getInstance());
      addTearDown(h.dispose);
      final c = await h.open(launch);
      expect(c.canOfferSecondChance, isFalse);
      while (h.state(launch).phase == GamePhase.playing) {
        playMove(c, h.state(launch));
      }
      for (var i = 0; i < 20 && h.state(launch).result == null; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      final cleared = h.analytics.named(AnalyticsEvents.boardCleared).single;
      expect(cleared['layout_id'], 'sprout');
      expect(cleared['tiles'], 40);
      expect(cleared['lifetime_clears'], 1);
      expect(h.state(launch).coach, isNull);
    });
  });

  group('observability', () {
    test('board_abandon fires once per attempt, with help used and the deadlock flag', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      c.useHint();
      playMove(c, h.state(launch));
      c.handleLifecycle(AppLifecycleState.paused);
      c.handleLifecycle(AppLifecycleState.resumed);
      await c.quit();
      final abandon = h.analytics.named(AnalyticsEvents.boardAbandon).single;
      expect(abandon['trigger'], 'background');
      expect(abandon['hints'], 1);
      expect(abandon['undos'], 0);
      expect(abandon['shuffles'], 0);
      expect(abandon['deadlocked'], 0);
      await pumpEventQueue();
      expect(h.repo.abandoned.single.layoutId, 'turtle', reason: 'leaving the board sends the attempt as abandoned, once');
      expect(h.crash.keys['layout_id'], 'turtle');
      expect(h.crash.keys['tiles_left'], 142);
    });

    test('restart logs board_abandon(restart) and sends the replaced attempt as abandoned', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      h.clock.advance(4000);
      playMove(c, h.state(launch));
      await c.restart();
      await pumpEventQueue();
      expect(h.analytics.named(AnalyticsEvents.boardAbandon).single['trigger'], 'restart');
      final r = h.repo.abandoned.single;
      expect(r.outcome, GameOutcome.abandoned);
      expect((r.layoutId, r.seed, r.timeMs, r.tilesMatched, r.stars), ('turtle', 42, 4000, 2, 0));
      expect(h.repo.results, isEmpty, reason: 'abandoned attempts never count locally');

      // The new attempt can be abandoned again, once.
      playMove(c, h.state(launch));
      c.handleLifecycle(AppLifecycleState.paused);
      expect(h.analytics.named(AnalyticsEvents.boardAbandon).map((e) => e['trigger']), ['restart', 'background']);
    });

    test('backgrounding alone sends nothing; quitting before any move sends nothing', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      c.handleLifecycle(AppLifecycleState.paused);
      c.handleLifecycle(AppLifecycleState.resumed);
      await c.quit();
      await pumpEventQueue();
      expect(h.repo.abandoned, isEmpty);
    });

    test('a restart before any move sends nothing to the backend', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      await c.restart();
      await pumpEventQueue();
      expect(h.repo.abandoned, isEmpty);
    });

    test('quitting a deadlocked board gives it up: abandoned result, deadlocked = 1', () async {
      final h = Harness();
      addTearDown(h.dispose);
      final dead = stateWithFaces(stacksLayout, deadlockFaces).copyWith(moveLog: const [LogHint(HintKind.credit)]);
      await h.repo.saveGame('stacks', stateJson: dead.toJson(), elapsedMs: 1000, fractionCleared: 0);
      const launch = GameLaunch.layout('stacks');
      final c = await h.open(launch);
      await c.quit();
      await pumpEventQueue();
      expect(h.analytics.named(AnalyticsEvents.boardAbandon).single['deadlocked'], 1);
      expect(h.repo.abandoned.single.layoutId, 'stacks');
      expect(await h.repo.loadSavedGame('stacks'), isNotNull, reason: 'still resumable');
    });

    test('days_since_install on board events', () async {
      final h = Harness(installDate: DateTime.now().subtract(const Duration(days: 3)));
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('pair');
      final c = await h.open(launch);
      expect(h.analytics.named(AnalyticsEvents.layoutStart).single['days_since_install'], 3);
      playMove(c, h.state(launch));
      await pumpEventQueue();
      expect(h.analytics.named(AnalyticsEvents.boardCleared).single['days_since_install'], 3);
    });

    test('daily_start carries replay and resumed; daily_complete the streak', () async {
      const daily = DailyStatus(date: '2026-11-16', layoutId: 'pair', seed: 99, firstClearMs: 5000);
      final h = Harness(daily: daily);
      addTearDown(h.dispose);
      const launch = GameLaunch.daily();
      final c = await h.open(launch);
      expect(h.analytics.named(AnalyticsEvents.dailyStart).single, {'layout_id': 'pair', 'replay': 1, 'resumed': 0});
      playMove(c, h.state(launch));
      await pumpEventQueue();
      expect(h.analytics.named(AnalyticsEvents.dailyComplete).single, contains('streak'));
    });

    test('reward offers and no-moves choices are logged with the layout', () async {
      final h = Harness();
      addTearDown(h.dispose);
      const launch = GameLaunch.layout('turtle');
      final c = await h.open(launch);
      c
        ..logRewardOffer('hint', 'shown')
        ..logRewardOffer('hint', 'declined')
        ..logNoMovesChoice('shuffle', source: 'auto');
      await pumpEventQueue();
      expect(h.analytics.named(AnalyticsEvents.rewardOffer), [
        {'layout_id': 'turtle', 'kind': 'hint', 'result': 'shown'},
        {'layout_id': 'turtle', 'kind': 'hint', 'result': 'declined'},
      ]);
      expect(h.analytics.named(AnalyticsEvents.noMovesChoice).single,
          {'layout_id': 'turtle', 'choice': 'shuffle', 'source': 'auto', 'tiles_left': 144});
    });

    test('a corrupt save is a non-fatal and a fresh deal', () async {
      final h = Harness();
      addTearDown(h.dispose);
      await h.repo.saveGame('turtle', stateJson: const {'v': 'nope'}, elapsedMs: 1, fractionCleared: 0);
      const launch = GameLaunch.layout('turtle');
      await h.open(launch);
      expect(h.state(launch).resumed, isFalse);
      expect(h.crash.nonFatals, contains('game_save_corrupt'));
    });
  });
}
