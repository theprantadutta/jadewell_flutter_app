import 'dart:async';
import 'dart:isolate';
import 'dart:math' show min;
import 'dart:typed_data' show Int8List;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink, ProviderListenable;

import '../../data/api/install_identity.dart' show daysSinceInstall;
import '../../data/models/catalogue.dart';
import '../../data/models/progress.dart';
import '../../data/repositories/repositories.dart';
import '../../engine/commands.dart' as cmd;
import '../../engine/engine.dart';
import '../../platform/ads/ad_service.dart';
import '../../platform/analytics/analytics_service.dart';
import '../../platform/audio/audio_service.dart';
import '../../platform/crash/crash_reporter.dart';
import '../../platform/haptics/haptic_service.dart';
import '../app_providers.dart';
import '../data_providers.dart';
import '../platform_providers.dart';
import 'game_clock.dart';
import 'game_launch.dart';
import 'game_providers.dart';
import 'game_view_state.dart';

/// One board's controller (docs/ARCHITECTURE.md §4): loads or resumes the
/// board, owns the clock, applies engine commands, persists, records the
/// result and fires analytics, audio and haptics. Kept alive for the board's
/// lifetime; the screen calls [release] when the board is left.
final gameControllerProvider = NotifierProvider.autoDispose.family<GameController, GameViewState, GameLaunch>(
  GameController.new,
);

/// How long a hint stays up (MOTION_SPEC §3).
const kHintDuration = Duration(milliseconds: 2100);

/// Matches at most this far apart build a combo (MOTION_SPEC §4).
const kComboWindowMs = 4000;

/// Delay between a move and the debounced save.
const kSaveDebounce = Duration(milliseconds: 400);

/// Head-start reward size (docs/ARCHITECTURE.md §7).
const kHeadStartHints = 2;

/// Minimum time between "Second chance" offers for the same layout.
const kSecondChanceCooldown = Duration(hours: 12);

class GameController extends Notifier<GameViewState> {
  GameController(this.launch);

  final GameLaunch launch;

  late GameClock _clock;
  late ProgressRepository _repo;
  late AnalyticsService _analytics;
  late CrashReporter _crash;
  late StatsRepository _stats;
  DateTime? _installDate;

  /// Boards this player has cleared (analytics `lifetime_clears`); null if
  /// stats could not be read. Read once per load, bumped on each clear.
  int? _lifetimeClears;
  late AudioService _audio;
  late HapticService _haptics;
  late AdService _ads;
  KeepAliveLink? _keepAlive;
  AppLifecycleListener? _lifecycle;
  final StreamController<GameEvent> _events = StreamController.broadcast(sync: true);
  Timer? _saveTimer;
  Timer? _hintTimer;
  bool _background = false;
  bool _inactive = false;
  bool _dirty = false;
  int? _dailySeed;

  /// Head-start hints granted to this board (carried through a restart).
  int _bonusHints = 0;
  bool _bonusSpent = false;

  /// The last hinted pair, while the board has not changed since.
  (int, int)? _lastHint;
  Timer? _comboTimer;

  /// A dialog of the board is open (set by the screen): coming back to the
  /// app then resumes the board, or the dialog's buttons would do nothing.
  bool dialogOpen = false;
  int _lastMatchMs = -kComboWindowMs * 2;

  /// This board is the catalogue's starter board.
  bool _starter = false;

  /// The first-move coach is still waiting for this player's first match.
  bool _coaching = false;

  /// Last published state (readable while disposing).
  GameViewState? _latest;

  /// This attempt (deal) already logged `board_abandon` (once per attempt,
  /// whatever comes first: background, quit or restart).
  bool _abandonLogged = false;

  /// This attempt already sent its abandoned result to the backend.
  bool _abandonReported = false;

  /// "No moves" was hit during this attempt (`board_abandon.deadlocked`).
  bool _deadlockSeen = false;

  /// Engine events of this board, for the board's animations. Delivered
  /// synchronously, right after the state they belong to is published.
  Stream<GameEvent> get events => _events.stream;

  /// Board clock in ms (the timer pill polls this; it only changes while running).
  int get elapsedMs => _clock.elapsedMs;
  bool get clockRunning => _clock.isRunning;

  @override
  bool updateShouldNotify(GameViewState previous, GameViewState next) {
    _latest = next;
    return !identical(previous, next);
  }

  @override
  GameViewState build() {
    _clock = ref.read(gameClockFactoryProvider)();
    _repo = ref.read(progressRepositoryProvider);
    _analytics = ref.read(analyticsProvider);
    _crash = ref.read(crashReporterProvider);
    _installDate = ref.read(installDateProvider);
    _stats = ref.read(statsRepositoryProvider);
    _audio = ref.read(audioProvider);
    _haptics = ref.read(hapticsProvider);
    _ads = ref.read(adServiceProvider);
    _keepAlive = ref.keepAlive();
    _lifecycle = AppLifecycleListener(onStateChange: handleLifecycle);
    ref.onDispose(_dispose);
    Future.microtask(_load);
    return GameViewState(launch: launch);
  }

  // ---------------------------------------------------------------- loading

  Future<void> _load() async {
    try {
      final catalogue = await _readFuture(catalogueProvider.future);
      final LayoutInfo info;
      String? dailyDate;
      var dailyCleared = false;
      if (launch.daily) {
        final daily = await _readFuture(dailyProvider.future);
        info = catalogue.layout(daily.layoutId);
        dailyDate = daily.date;
        _dailySeed = daily.seed;
        dailyCleared = daily.clearedToday;
      } else {
        info = catalogue.layout(launch.layoutId);
      }
      final chapterName = catalogue.chapterName(info.chapterId);
      _starter = !launch.daily && catalogue.isStarter(info.id);

      GameState? game;
      var elapsed = 0;
      if (launch.seed == null) {
        // A daily started before dailies had their own save is under the
        // layout's id; the seed check below tells it apart.
        final saved = await _repo.loadSavedGame(_saveKey(info.id)) ??
            (launch.daily ? await _repo.loadSavedGame(info.id) : null);
        if (saved != null) {
          try {
            final g = GameState.fromJson(info.layout, saved.stateJson);
            if (!g.isCleared && (!launch.daily || g.seed == _dailySeed)) {
              game = g;
              elapsed = saved.elapsedMs;
            }
          } on FormatException catch (e, st) {
            debugPrint('game: discarding saved board for ${info.id}: $e');
            _crash.recordNonFatal(e, st, reason: 'game_save_corrupt', keys: {'layout_id': info.id});
          }
        }
      }
      final resumed = game != null;
      final clears = _readLifetimeClears(); // runs alongside the deal
      game ??= await ref.read(gameDealerProvider)(info.layout, _newSeed(), info.parMs);
      _lifetimeClears = await clears;
      if (!ref.mounted) return;

      _bonusHints = ref.read(headStartBonusProvider);
      if (_bonusHints > 0) game = cmd.grantHint(game, count: _bonusHints).$1;
      // Spent on a board that has moves; a board left untouched keeps it for
      // the next one.
      if (game.moveLog.isNotEmpty) _spendBonus();

      _clock.reset(elapsed);
      // A brand-new player's starter board coaches the first move, unless
      // the tutorial just did.
      _coaching = _starter &&
          (_lifetimeClears ?? 0) == 0 &&
          game.tilesMatched == 0 &&
          !ref.read(tutorialFinishedProvider);
      state = state.copyWith(
        phase: GamePhase.playing,
        info: info,
        chapterName: chapterName,
        game: game,
        dealId: 1,
        resumed: resumed,
        dailyDate: dailyDate,
        coach: () => _coaching ? cmd.findHint(game!) : null,
      );
      _newAttempt();
      _setCrashKeys();
      _logBoard(AnalyticsEvents.layoutStart, {
        'layout_id': info.id,
        'daily': launch.daily ? 1 : 0,
        'resumed': resumed ? 1 : 0,
        'tiles': info.tileCount,
      });
      if (launch.daily) {
        // `replay`: today's daily was already cleared (an unranked replay);
        // `resumed`: a saved board continued, not a new start.
        _log(AnalyticsEvents.dailyStart, {
          'layout_id': info.id,
          'replay': dailyCleared ? 1 : 0,
          'resumed': resumed ? 1 : 0,
        });
      }
      _syncClock();
      _ads.onBoardStarted(); // a late interstitial for the previous clear must not land on this board
      if (game.isDeadlocked) _emit(const [Deadlock()], source: _Source.system);
    } catch (e, st) {
      debugPrint('game: failed to load $launch: $e\n$st');
      _crash.recordNonFatal(e, st, reason: 'game_load', keys: {'launch': launch.daily ? 'daily' : launch.layoutId});
      if (!ref.mounted) return;
      state = state.copyWith(phase: GamePhase.failed, error: e);
    }
  }

  /// Where this board is saved: the daily apart from the same layout in the
  /// collection, so neither overwrites or clears the other.
  String _saveKey(String layoutId) => launch.daily ? kDailySaveKey : layoutId;

  /// Awaits a provider's future while listening to it, so a stream provider
  /// is not paused for lack of listeners (Riverpod 3).
  Future<T> _readFuture<T>(ProviderListenable<Future<T>> future) async {
    final sub = ref.listen(future, (_, _) {});
    try {
      return await sub.read();
    } finally {
      sub.close();
    }
  }

  int _newSeed() => launch.seed ?? (launch.daily ? _dailySeed! : ref.read(gameSeedSourceProvider)());

  // ------------------------------------------------------------- commands

  bool get _canPlay => state.phase == GamePhase.playing && !state.paused && state.busy == null && state.game != null;

  /// A tap on board position [pos]. Any tap clears a showing hint.
  void tap(int pos) {
    if (!_canPlay) return;
    final (next, events) = cmd.select(state.game!, pos, elapsedMs: _clock.elapsedMs);
    _apply(next, events, source: _Source.tap, clearHint: true);
  }

  /// Hint button. Shows a free hint when one is left; otherwise returns what
  /// the screen should offer instead ([HintAvailability.noMoves]: the free
  /// shuffle, never an ad; [HintAvailability.needsReward]: the video offer).
  HintAvailability useHint() {
    if (!_canPlay) return HintAvailability.none;
    // Nothing changed since the last hint: point at the same pair again
    // instead of spending another one on it.
    final last = _lastHint;
    if (last != null) {
      state = state.copyWith(hint: () => last);
      _startHintTimer();
      _audio.play(Sfx.hint);
      return HintAvailability.free;
    }
    final availability = state.hintAvailability;
    if (availability == HintAvailability.free) _applyHint();
    return availability;
  }

  /// Plays a rewarded video for a hint. Only when a matching pair exists
  /// (otherwise the reward could not resolve); the hint is granted only if
  /// the ad reports the reward. Returns how it ended ([RewardResult.earned]:
  /// the hint is showing).
  Future<RewardResult> watchAdForHint() async {
    if (!_canPlay || state.hintAvailability != HintAvailability.needsReward) return RewardResult.unavailable;
    final viaPlus = plus;
    final result = await _playRewarded(RewardBusy.hint, RewardedPlacement.hint);
    if (!result.granted || !ref.mounted) return result;
    if (state.game == null || state.game!.availableMoves.isEmpty) return RewardResult.notApplied;
    state = state.copyWith(game: cmd.grantHint(state.game!).$1);
    _applyHint(kind: viaPlus ? 'plus' : 'rewarded');
    return result;
  }

  /// Set when another extra hint or shuffle would be refused on this board:
  /// the screen says so instead of offering one.
  RewardResult? get helpLimit => _ads.boardHelpLimit;

  /// The player owns Jadewell Plus: the rewarded offers grant their reward
  /// without a video (the ad service enforces the same per-board cap), with
  /// exactly the same game rules (an extra hint or shuffle costs the third
  /// star as a rewarded one does). docs/ADS.md, "Jadewell Plus".
  bool get plus => _ads.plus;

  /// [kind]: `free`, `rewarded` (after a video) or `plus` (Plus, no video).
  void _applyHint({String kind = 'free'}) {
    final (next, events) = cmd.hint(state.game!);
    _apply(next, events, source: _Source.system);
    final shown = events.whereType<HintShown>().firstOrNull;
    if (shown != null) {
      _log(AnalyticsEvents.hintUsed, {'layout_id': state.info!.id, 'kind': kind});
    }
  }

  void undo() {
    if (!_canPlay) return;
    final (next, events) = cmd.undo(state.game!);
    if (identical(next, state.game)) return;
    _lastMatchMs = -kComboWindowMs * 2;
    _apply(next, events, source: _Source.system, clearHint: true, combo: 0);
    _log(AnalyticsEvents.undoUsed, {'layout_id': state.info!.id});
  }

  /// Uses a free shuffle credit (after the confirm dialog). False when none
  /// is left or the board admits no shuffle.
  bool shuffleWithCredit() => _shuffle(free: false, rewarded: false);

  /// The always-free shuffle from the "No moves" sheet.
  bool shuffleFromDeadlock() => _shuffle(free: true, rewarded: false);

  /// Plays a rewarded video for a shuffle (after the free ones are spent).
  Future<RewardResult> watchAdForShuffle() async {
    if (!_canPlay || state.shuffleAvailability != ShuffleAvailability.needsReward) return RewardResult.unavailable;
    final viaPlus = plus;
    final result = await _playRewarded(RewardBusy.shuffle, RewardedPlacement.shuffle);
    if (!result.granted || !ref.mounted) return result;
    return _shuffle(free: false, rewarded: true, viaPlus: viaPlus) ? result : RewardResult.notApplied;
  }

  bool _shuffle({required bool free, required bool rewarded, bool viaPlus = false}) {
    if (!_canPlay) return false;
    final (next, events) = cmd.shuffle(state.game!, free: free, rewarded: rewarded, elapsedMs: _clock.elapsedMs);
    if (identical(next, state.game)) {
      _emit(events, source: _Source.system);
      return false;
    }
    _apply(next, events, source: _Source.system, clearHint: true);
    final kind = free ? 'deadlock' : (rewarded ? (viaPlus ? 'plus' : 'rewarded') : 'free');
    _log(AnalyticsEvents.shuffleUsed, {'layout_id': state.info!.id, 'kind': kind});
    return true;
  }

  // ------------------------------------------------- autoplay (QA, demo mode)

  bool _autoplaying = false;

  /// DEBUG AND PROFILE BUILDS ONLY (never release): plays the board to the
  /// end through the normal [tap] path (real move log, timing, animations,
  /// audio and haptics), so a full board can be checked on a device and its
  /// frame rate measured (docs/PERFORMANCE.md).
  ///
  /// The solver runs on a background isolate, once per board and again only
  /// after a shuffle, so the autoplay itself never costs a UI frame. With
  /// [extras], it also uses a hint every 7th pair, undoes and replays every
  /// 11th pair and shuffles once a third of the way in, so those animations
  /// are measured too.
  Future<void> demoPlay({
    Duration perTap = const Duration(milliseconds: 260),
    bool extras = true,
  }) async {
    if (kReleaseMode || _autoplaying) return;
    _autoplaying = true;
    try {
      var plan = await _solveInBackground();
      var played = 0;
      var shuffled = false;
      while (plan != null && plan.isNotEmpty) {
        if (!await _waitPlayable()) return;
        final total = state.game!.remaining.length ~/ 2 + played;
        if (extras && !shuffled && played >= total ~/ 3 && state.shuffleAvailability == ShuffleAvailability.free) {
          shuffled = true;
          if (shuffleWithCredit()) {
            await Future<void>.delayed(perTap * 4); // shuffle animation
            plan = await _solveInBackground();
            continue;
          }
        }
        final (a, b) = plan.removeAt(0);
        if (extras && played > 0 && played % 7 == 0 && state.hintAvailability == HintAvailability.free) {
          useHint();
          await Future<void>.delayed(perTap * 3); // hint glow
          if (!await _waitPlayable()) return;
        }
        final g = state.game!;
        if (g.selected != null) tap(g.selected!); // clear a stray selection
        tap(a);
        await Future<void>.delayed(perTap);
        if (!await _waitPlayable()) return;
        tap(b);
        played++;
        await Future<void>.delayed(perTap * 2);
        if (extras && played % 11 == 0 && state.game!.remaining.length > 0 && _canPlay) {
          undo(); // the pair comes back; play it again
          await Future<void>.delayed(perTap * 2);
          if (!await _waitPlayable()) return;
          tap(a);
          await Future<void>.delayed(perTap);
          if (!await _waitPlayable()) return;
          tap(b);
          await Future<void>.delayed(perTap * 2);
        }
      }
    } finally {
      _autoplaying = false;
    }
  }

  /// Back-compat name for the long-press-the-timer QA autoplay.
  Future<void> debugAutoplay() => demoPlay(extras: false, perTap: const Duration(milliseconds: 220));

  /// Waits (up to 5 s) for a board that takes taps, e.g. after a modal.
  Future<bool> _waitPlayable() async {
    for (var i = 0; i < 50; i++) {
      if (!ref.mounted) return false;
      if (_canPlay) return true;
      if (state.phase != GamePhase.playing) return false;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return false;
  }

  Future<List<(int, int)>?> _solveInBackground() async {
    final g = state.game;
    if (g == null) return null;
    final layout = g.layout, faces = Int8List.fromList(g.faces), remaining = g.remaining;
    final r = await Isolate.run(() => solve(layout, faces, remaining: remaining));
    if (r is! SolveSolvable || r.solution.isEmpty) {
      debugPrint('game: autoplay stopped ($r)');
      return null;
    }
    return [...r.solution];
  }

  // ------------------------------------------------------ second chance

  /// "Second chance" (docs/ARCHITECTURE.md §7): offered when the player comes
  /// back to a saved board and has already spent free hints or shuffles. At
  /// most once per layout per [kSecondChanceCooldown]; never with Remove ads
  /// alone (it is a video offer that appears on its own), but offered to
  /// Plus owners as a free perk, with the same rules.
  bool get canOfferSecondChance {
    final s = state;
    final g = s.game;
    if (!_canPlay || g == null || !s.resumed || (_ads.adsRemoved && !_ads.plus) || _starter) return false;
    if (g.freeHintsLeft > 0 && g.freeShufflesLeft > 0) return false;
    final last = ref.read(sharedPreferencesProvider).getInt(_secondChanceKey);
    return last == null || DateTime.now().millisecondsSinceEpoch - last >= kSecondChanceCooldown.inMilliseconds;
  }

  String get _secondChanceKey => 'second_chance_at_${state.info?.id}';

  /// Records that the offer was shown (whether or not the player watched).
  void markSecondChanceOffered() =>
      unawaited(ref.read(sharedPreferencesProvider).setInt(_secondChanceKey, DateTime.now().millisecondsSinceEpoch));

  /// Plays the rewarded interstitial (Plus: none); grants +1 hint and +1
  /// shuffle only if the ad paid out.
  Future<RewardResult> watchSecondChance() async {
    if (!_canPlay) return RewardResult.unavailable;
    final viaPlus = plus;
    state = state.copyWith(busy: () => RewardBusy.secondChance);
    _syncClock();
    var result = RewardResult.unavailable;
    try {
      result = await _ads.showRewardedInterstitial(RewardedInterstitialPlacement.secondChance);
    } catch (e, st) {
      debugPrint('game: second chance ad failed: $e');
      _crash.recordNonFatal(e, st, reason: 'ad_second_chance_throw');
    }
    if (!ref.mounted) return RewardResult.unavailable;
    state = state.copyWith(busy: () => null);
    _syncClock();
    if (!result.granted) return result;
    if (state.game == null) return RewardResult.notApplied;
    final withHint = cmd.grantHint(state.game!).$1;
    state = state.copyWith(game: cmd.grantShuffle(withHint).$1);
    _log(AnalyticsEvents.secondChance, {'layout_id': state.info!.id, 'kind': viaPlus ? 'plus' : 'rewarded'});
    return result;
  }

  Future<RewardResult> _playRewarded(RewardBusy busy, RewardedPlacement placement) async {
    state = state.copyWith(busy: () => busy);
    _syncClock();
    var result = RewardResult.unavailable;
    try {
      result = await _ads.showRewarded(placement);
    } catch (e, st) {
      debugPrint('game: rewarded ad failed: $e');
      _crash.recordNonFatal(e, st, reason: 'ad_rewarded_throw', keys: {'placement': placement.name});
    }
    if (!ref.mounted) return RewardResult.unavailable;
    state = state.copyWith(busy: () => null);
    _syncClock();
    return result;
  }

  /// Deals a fresh board (the daily re-deals the same seed). Spent credits
  /// reset with the board.
  Future<void> restart() async {
    final info = state.info;
    if (info == null || state.phase == GamePhase.loading) return;
    if (state.phase == GamePhase.playing) {
      // The attempt being replaced ends here, unfinished.
      _logAbandon('restart');
      _reportAbandoned();
    }
    _saveTimer?.cancel();
    _clearHintTimer();
    _dirty = false;
    // Head-start hints not used yet move to the new deal.
    final carried = min(_bonusHints, state.game?.freeHintsLeft ?? 0);
    var game = await ref.read(gameDealerProvider)(info.layout, _newSeed(), info.parMs);
    if (!ref.mounted) return;
    _bonusHints = carried;
    if (carried > 0) game = cmd.grantHint(game, count: carried).$1;
    _lastHint = null;
    unawaited(_guard(_repo.clearSavedGame(_saveKey(info.id))));
    _clock.reset();
    _lastMatchMs = -kComboWindowMs * 2;
    state = state.copyWith(
      phase: GamePhase.playing,
      game: game,
      dealId: state.dealId + 1,
      pauseReason: () => null,
      hint: () => null,
      coach: () => _coaching ? cmd.findHint(game) : null,
      combo: 0,
      resumed: false,
    );
    _newAttempt();
    _setCrashKeys();
    _logBoard(AnalyticsEvents.layoutStart, {
      'layout_id': info.id,
      'daily': launch.daily ? 1 : 0,
      'restart': 1,
      'tiles': info.tileCount,
    });
    _ads.onBoardStarted(); // a new attempt: its extra help starts over
    _syncClock();
  }

  // ----------------------------------------------------------- pause, exit

  void pause([PauseReason reason = PauseReason.user]) {
    if (state.phase != GamePhase.playing || state.paused) return;
    state = state.copyWith(pauseReason: () => reason, hint: () => null);
    _clearHintTimer();
    _syncClock();
    _setCrashKeys();
    unawaited(_flushSave());
  }

  void resume() {
    if (!state.paused) return;
    state = state.copyWith(pauseReason: () => null);
    _syncClock();
  }

  /// Leaves the board: saves it for Resume, fires `board_abandon`, sends
  /// the attempt as abandoned (after at least one move), and releases the
  /// controller. A board resumed later is a new attempt: if it is cleared
  /// then, the backend sees one abandoned and one cleared attempt
  /// (docs/ANALYTICS.md, "Clear rate").
  Future<void> quit() async {
    if (state.phase == GamePhase.playing) {
      _logAbandon('quit');
      _reportAbandoned();
      await _flushSave();
    }
    release();
  }

  /// Releases the keep-alive link so the controller disposes once the screen
  /// stops listening.
  void release() {
    _keepAlive?.close();
    _keepAlive = null;
  }

  /// App lifecycle (wired to an [AppLifecycleListener]; public for tests).
  void handleLifecycle(AppLifecycleState lifecycle) {
    switch (lifecycle) {
      case AppLifecycleState.resumed:
        _background = false;
        _inactive = false;
        if (dialogOpen && state.pauseReason == PauseReason.background) resume();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        _inactive = true;
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _inactive = true;
        // A full-screen rewarded ad also backgrounds the activity: not an abandon.
        if (!_background && state.busy == null) {
          _background = true;
          if (state.phase == GamePhase.playing && state.game != null) {
            _logAbandon('background');
            _setCrashKeys();
            if (!state.paused) state = state.copyWith(pauseReason: () => PauseReason.background, hint: () => null);
            _clearHintTimer();
            unawaited(_flushSave());
          }
        }
    }
    if (ref.mounted) _syncClock();
  }

  /// Starts a new attempt (a deal or resumed board): `board_abandon` and the
  /// abandoned result may fire again, once each.
  void _newAttempt() {
    _abandonLogged = false;
    _abandonReported = false;
    _deadlockSeen = false;
  }

  /// `board_abandon`, at most once per attempt (background then quit is one
  /// abandon, not two).
  void _logAbandon(String trigger) {
    if (_abandonLogged) return;
    _abandonLogged = true;
    final s = state;
    final g = s.game;
    _logBoard(AnalyticsEvents.boardAbandon, {
      'layout_id': s.info?.id ?? launch.layoutId,
      'daily': launch.daily ? 1 : 0,
      'tiles': ?s.info?.tileCount,
      'tiles_left': s.tilesLeft,
      'time_ms': _clock.elapsedMs,
      'trigger': trigger,
      'deadlocked': _deadlockSeen ? 1 : 0,
      if (g != null) ...{'hints': g.hintsUsed, 'undos': g.undos, 'shuffles': g.shufflesUsed},
    });
  }

  /// Sends this attempt to the backend as `outcome: abandoned` (restart, or
  /// leaving the board), once, and only after a move. Local
  /// progress, stats, streaks and bests are untouched
  /// ([ProgressRepository.recordAbandoned]).
  void _reportAbandoned() {
    final s = state;
    final g = s.game;
    final info = s.info;
    if (_abandonReported || g == null || info == null || g.moveLog.isEmpty || g.isCleared) return;
    _abandonReported = true;
    unawaited(_guard(_repo.recordAbandoned(GameResult(
      layoutId: info.id,
      seed: g.seed,
      generatorVersion: g.generatorVersion,
      outcome: GameOutcome.abandoned,
      timeMs: _clock.elapsedMs,
      stars: 0,
      hintsUsed: g.hintsUsed,
      undos: g.undos,
      shufflesUsed: g.shufflesUsed,
      tilesMatched: g.tilesMatched,
      longestStreak: g.longestStreak,
      playedAt: DateTime.now(),
      dailyDate: launch.daily ? s.dailyDate : null,
    ))));
  }

  /// Board context on every later crash or non-fatal.
  void _setCrashKeys() {
    final s = state;
    _crash
      ..setKey(CrashKeys.layoutId, s.info?.id ?? launch.layoutId)
      ..setKey(CrashKeys.daily, launch.daily)
      ..setKey(CrashKeys.tilesLeft, s.tilesLeft);
    if (_lifetimeClears != null) _crash.setKey(CrashKeys.lifetimeClears, _lifetimeClears!);
  }

  // ------------------------------------------------- UI-driven analytics

  /// A rewarded offer on the board: [kind] `hint` / `shuffle` /
  /// `second_chance`; [result] `shown` / `accepted` / `declined` /
  /// `unavailable` / `plus` (granted through Plus, no video) (docs/ANALYTICS.md).
  void logRewardOffer(String kind, String result) {
    if (!ref.mounted) return;
    _log(AnalyticsEvents.rewardOffer, {'layout_id': state.info?.id ?? launch.layoutId, 'kind': kind, 'result': result});
  }

  /// The player's answer on the "No moves" sheet: [choice] `shuffle` /
  /// `undo` / `restart` / `dismissed`; [source] what opened it (`auto` when
  /// the board deadlocked, `hint` or `shuffle` for the buttons).
  void logNoMovesChoice(String choice, {required String source}) {
    if (!ref.mounted) return;
    _log(AnalyticsEvents.noMovesChoice, {
      'layout_id': state.info?.id ?? launch.layoutId,
      'choice': choice,
      'source': source,
      'tiles_left': state.tilesLeft,
    });
  }

  void _syncClock() {
    final s = state;
    final run = s.phase == GamePhase.playing && !s.paused && s.busy == null && !_background && !_inactive;
    if (run && !_clock.isRunning) {
      _clock.start();
    } else if (!run && _clock.isRunning) {
      _clock.stop();
    }
  }

  // ----------------------------------------------------- applying changes

  void _apply(GameState next, List<GameEvent> events, {required _Source source, bool clearHint = false, int? combo}) {
    final prev = state.game;
    var nextCombo = combo ?? state.combo;
    (int, int)? hintPair = clearHint ? null : state.hint;
    for (final e in events) {
      if (e is Matched) {
        final now = next.lastElapsedMs;
        nextCombo = now - _lastMatchMs <= kComboWindowMs ? nextCombo + 1 : 1;
        _lastMatchMs = now;
      } else if (e is HintShown) {
        hintPair = _lastHint = (e.a, e.b);
      }
    }
    if (events.any((e) => e is Matched || e is Undone || e is Shuffled)) _lastHint = null;
    if (clearHint && state.hint != null) _clearHintTimer();
    if (hintPair != null && hintPair != state.hint) _startHintTimer();
    final coach = _nextCoach(next, matched: events.any((e) => e is Matched));
    state = state.copyWith(game: next, combo: nextCombo, hint: () => hintPair, coach: () => coach);
    if (next.moveLog.isNotEmpty) _spendBonus();
    if (nextCombo > 0 && events.any((e) => e is Matched)) _startComboTimer();
    _emit(events, source: source, combo: nextCombo);
    if (!identical(prev, next)) {
      _dirty = true;
      _scheduleSave();
    }
    final cleared = events.whereType<Cleared>().firstOrNull;
    if (cleared != null) unawaited(_onCleared(cleared.stats));
  }

  /// The coach pair after a change: gone for good after the first match;
  /// re-picked when a shuffle has broken the shown pair.
  (int, int)? _nextCoach(GameState next, {required bool matched}) {
    if (!_coaching) return null;
    if (matched) {
      _coaching = false;
      _log(AnalyticsEvents.coachComplete, {'layout_id': state.info!.id, 'time_ms': next.lastElapsedMs});
      return null;
    }
    final c = state.coach;
    if (c != null && next.availableMoves.contains(c)) return c;
    return cmd.findHint(next);
  }

  void _emit(List<GameEvent> events, {required _Source source, int combo = 0}) {
    final mismatch = events.any((e) => e is Mismatch);
    for (final e in events) {
      if (!_events.isClosed) _events.add(e);
      switch (e) {
        case Selected():
          if (!mismatch) _haptics.light();
          _audio.play(Sfx.select);
        case Deselected():
          if (source == _Source.tap) _audio.play(Sfx.deselect);
        case Matched():
          combo >= 5 ? _haptics.heavy() : _haptics.medium();
          _audio.play(Sfx.match);
        case Mismatch():
          _haptics.light();
          _audio.play(Sfx.mismatch);
        case Blocked():
          _haptics.selectionError();
          _audio.play(Sfx.blocked);
        case Shuffled():
          _audio.play(Sfx.shuffle);
        case Undone():
          _audio.play(Sfx.undo);
        case HintShown():
          _audio.play(Sfx.hint);
        case Deadlock():
          _deadlockSeen = true;
          _setCrashKeys();
          _log(AnalyticsEvents.deadlockShown, {'layout_id': state.info?.id ?? launch.layoutId, 'tiles_left': state.tilesLeft});
        case Cleared():
          _audio.play(Sfx.clear);
        case Rejected():
          break;
      }
    }
  }

  void _spendBonus() {
    if (_bonusSpent || _bonusHints == 0) return;
    _bonusSpent = true;
    ref.read(headStartBonusProvider.notifier).take();
  }

  /// The run of quick matches is over once its window has passed.
  void _startComboTimer() {
    _comboTimer?.cancel();
    _comboTimer = Timer(const Duration(milliseconds: kComboWindowMs), () {
      if (ref.mounted && state.combo != 0) state = state.copyWith(combo: 0);
    });
  }

  void _startHintTimer() {
    _hintTimer?.cancel();
    _hintTimer = Timer(kHintDuration, () {
      if (ref.mounted && state.hint != null) state = state.copyWith(hint: () => null);
    });
  }

  void _clearHintTimer() {
    _hintTimer?.cancel();
    _hintTimer = null;
  }

  // ------------------------------------------------------------- clearing

  Future<void> _onCleared(ClearStats stats) async {
    _saveTimer?.cancel();
    _dirty = false;
    _clearHintTimer();
    final s = state;
    final info = s.info!;
    final game = s.game!;
    state = s.copyWith(phase: GamePhase.cleared, hint: () => null, coach: () => null);
    _syncClock();
    final stars = starsFor(
      timeMs: stats.elapsedMs,
      parMs: info.parMs,
      hintsUsed: stats.hintsUsed,
      rewardedShuffles: stats.rewardedShuffles,
    );
    final result = GameResult(
      layoutId: info.id,
      seed: game.seed,
      generatorVersion: game.generatorVersion,
      outcome: GameOutcome.cleared,
      timeMs: stats.elapsedMs,
      stars: stars,
      hintsUsed: stats.hintsUsed,
      undos: stats.undos,
      shufflesUsed: stats.shufflesUsed,
      tilesMatched: stats.tilesMatched,
      longestStreak: stats.longestStreak,
      playedAt: DateTime.now(),
      dailyDate: launch.daily ? s.dailyDate : null,
      moveLog: launch.daily ? encodeMoveLog(game.moveLog) : null,
    );
    RecordOutcome? outcome;
    try {
      outcome = await _repo.recordResult(result);
    } catch (e, st) {
      debugPrint('game: recordResult failed: $e\n$st');
      _crash.recordNonFatal(e, st, reason: 'game_record_result', keys: {'layout_id': info.id});
    }
    final cleared = ClearedResult(
      layoutId: info.id,
      layoutName: info.name,
      chapterId: info.chapterId,
      chapterName: s.chapterName,
      tileCount: info.tileCount,
      isDaily: launch.daily,
      stats: stats,
      stars: stars,
      isNewBest: outcome?.isNewBest ?? false,
      previousBestMs: outcome?.previousBestMs,
      firstClear: (outcome?.progress.clears ?? 0) == 1,
      dailyDate: s.dailyDate,
    );
    if (!ref.mounted) return;
    ref.read(lastClearedProvider.notifier).set(cleared);
    state = state.copyWith(result: cleared);
    if (_lifetimeClears != null) _lifetimeClears = _lifetimeClears! + 1;
    _setCrashKeys();
    _logBoard(AnalyticsEvents.boardCleared, {
      'layout_id': info.id,
      'daily': launch.daily ? 1 : 0,
      'tiles': info.tileCount,
      'time_ms': stats.elapsedMs,
      'hints': stats.hintsUsed,
      'undos': stats.undos,
      'shuffles': stats.shufflesUsed,
      'stars': stars,
    });
    _log(AnalyticsEvents.starsEarned, {'layout_id': info.id, 'stars': stars});
    if (launch.daily) unawaited(_logDailyComplete(info.id, stats.elapsedMs, stars));
    ref.read(clearInterstitialShownProvider.notifier).set(false);
    unawaited(_guard(_ads.onBoardCleared(isDaily: launch.daily).then((shown) {
      if (ref.mounted) ref.read(clearInterstitialShownProvider.notifier).set(shown);
    })));
  }

  // ---------------------------------------------------------- persistence

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(kSaveDebounce, () => unawaited(_flushSave()));
  }

  /// Saves the board now (moves made and not cleared).
  Future<void> _flushSave() async {
    _saveTimer?.cancel();
    final s = state;
    final game = s.game;
    final info = s.info;
    if (game == null || info == null || s.phase != GamePhase.playing || game.moveLog.isEmpty) return;
    _dirty = false;
    await _guard(
      _repo.saveGame(
        _saveKey(info.id),
        stateJson: game.toJson(),
        elapsedMs: _clock.elapsedMs,
        fractionCleared: game.tilesMatched / game.layout.length,
      ),
    );
  }

  Future<void> _guard(Future<void> f, {String reason = 'game_storage'}) async {
    try {
      await f;
    } catch (e, st) {
      debugPrint('game: storage call failed: $e\n$st');
      _crash.recordNonFatal(e, st, reason: reason);
    }
  }

  void _log(String event, Map<String, Object> params) =>
      unawaited(_guard(_analytics.log(event, params), reason: 'analytics_log'));

  /// Board events also carry `lifetime_clears` (boards this player has
  /// cleared, counting this one for `board_cleared`), so first-board outcomes
  /// can be told apart from a regular's, and `days_since_install` (0 on the
  /// install day).
  void _logBoard(String event, Map<String, Object> params) => _log(event, {
        ...params,
        'lifetime_clears': ?_lifetimeClears,
        if (_installDate != null) 'days_since_install': daysSinceInstall(_installDate!, DateTime.now()),
      });

  /// `daily_complete` with the daily streak after this clear (left out when
  /// the streak can't be read in time).
  Future<void> _logDailyComplete(String layoutId, int timeMs, int stars) async {
    int? streak;
    try {
      final daily = await ref.read(dailyRepositoryProvider.future);
      streak = (await daily.watchToday().first.timeout(const Duration(seconds: 2))).streak;
    } catch (e) {
      debugPrint('game: daily streak unavailable: $e');
    }
    _log(AnalyticsEvents.dailyComplete, {'layout_id': layoutId, 'time_ms': timeMs, 'stars': stars, 'streak': ?streak});
  }

  Future<int?> _readLifetimeClears() async {
    try {
      return (await _stats.watch().first.timeout(const Duration(seconds: 2))).boardsCleared;
    } catch (e, st) {
      debugPrint('game: lifetime clears unavailable: $e');
      _crash.recordNonFatal(e, st, reason: 'game_lifetime_clears');
      return null;
    }
  }

  void _dispose() {
    final pending = _dirty || (_saveTimer?.isActive ?? false);
    _saveTimer?.cancel();
    _comboTimer?.cancel();
    _clearHintTimer();
    _lifecycle?.dispose();
    _clock.stop();
    final s = _latest;
    final game = s?.game;
    if (s != null && pending && game != null && s.info != null && s.phase == GamePhase.playing && game.moveLog.isNotEmpty) {
      unawaited(
        _guard(
          _repo.saveGame(
            _saveKey(s.info!.id),
            stateJson: game.toJson(),
            elapsedMs: _clock.elapsedMs,
            fractionCleared: game.tilesMatched / game.layout.length,
          ),
        ),
      );
    }
    unawaited(_events.close());
  }
}

/// What triggered a batch of events (audio differs for taps vs. side effects).
enum _Source { tap, system }
