import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../../engine/commands.dart' as cmd;
import '../../../engine/engine.dart';
import '../../../platform/audio/audio_service.dart';
import '../../../platform/haptics/haptic_service.dart';
import '../../../state/game/game_controller.dart' show kHintDuration;

/// The tutorial's lessons, in order, each with its own tiny board.
enum TutorialLesson {
  /// Two pairs, every tile free. One match finishes it.
  match([Position(0, 0, 0), Position(2, 0, 0), Position(0, 2, 0), Position(2, 2, 0)], [31, 4, 4, 31]),

  /// A row of four with a tile resting on each end: the ends are covered, the
  /// middle two are closed in. Only one order clears it.
  free(
    [
      Position(0, 1, 0), Position(2, 1, 0), Position(4, 1, 0), Position(6, 1, 0), //
      Position(0, 0, 1), Position(6, 0, 1),
    ],
    [32, 13, 13, 32, 4, 4],
  ),

  /// Two different flowers and two different seasons.
  bonus([Position(0, 0, 0), Position(2, 0, 0), Position(0, 2, 0), Position(2, 2, 0)], [34, 39, 41, 35]),

  /// Tiles to try Undo, Hint and Shuffle on. Nothing to finish.
  help([Position(0, 0, 0), Position(2, 0, 0), Position(5, 0, 0), Position(7, 0, 0)], [28, 31, 28, 31]);

  const TutorialLesson(this.positions, this.faces);

  /// In the engine's canonical order (z, y, x), like [faces].
  final List<Position> positions;
  final List<int> faces;

  /// The player has done what the lesson asks.
  bool isDone(GameState g) => switch (this) {
    match => g.tilesMatched > 0,
    free || bonus => g.isCleared,
    help => true,
  };

  GameState deal() => GameState(
    layout: Layout.fromPositions('tutorial_$name', positions),
    seed: 1,
    options: DealerOptions.production,
    faces: Int8List.fromList(faces),
    removed: TileSet.empty(positions.length),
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
    parMs: null,
  );
}

/// Why the tile just tapped stayed put.
enum BlockedWhy { covered, closedIn }

/// One lesson's board: the engine's own rules and the game's sounds and
/// haptics, with no clock, credits, saving, statistics or ads.
class PracticeGame extends ChangeNotifier {
  PracticeGame(this.lesson, {required this.audio, required this.haptics}) : _game = lesson.deal() {
    if (!done) _showCue();
  }

  final TutorialLesson lesson;
  final AudioService audio;
  final HapticService haptics;

  /// The pair glows again after this long without a move.
  static const idle = Duration(seconds: 6);

  GameState _game;
  GameState get game => _game;

  /// Changes when the board is dealt again.
  int dealId = 0;

  /// The pair to tap next, while it glows.
  (int, int)? cue;

  /// The pair the Hint button is showing.
  (int, int)? hint;

  /// Set by a tap on a blocked tile, until the next tap.
  BlockedWhy? blocked;

  final _events = StreamController<GameEvent>.broadcast(sync: true);
  Stream<GameEvent> get events => _events.stream;
  Timer? _idleTimer;
  Timer? _hintTimer;

  bool get done => lesson.isDone(_game);
  bool get canUndo => _game.history.isNotEmpty && !_game.isCleared;

  void tap(int pos) {
    _clearHint();
    blocked = null;
    _apply(cmd.select(_game, pos));
  }

  void undo() {
    _clearHint();
    _apply(cmd.undo(_game));
  }

  /// Practice never runs out of hints or shuffles.
  void useHint() => _apply(cmd.hint(_game.copyWith(freeHintsLeft: kFreeHintsPerBoard)));

  void shuffle() {
    _clearHint();
    _apply(cmd.shuffle(_game.copyWith(freeShufflesLeft: kFreeShufflesPerBoard), free: false, rewarded: false));
  }

  /// Fresh tiles once the board is empty, so the helpers can be tried again.
  void dealAgain() {
    _clearHint();
    _game = lesson.deal();
    dealId++;
    notifyListeners();
  }

  void _apply(cmd.CommandResult result) {
    final (next, events) = result;
    _game = next;
    for (final e in events) {
      switch (e) {
        case Blocked(:final tile, :final blockers):
          final above = next.layout.coveredBy(tile);
          blocked = blockers.any(above.contains) ? BlockedWhy.covered : BlockedWhy.closedIn;
        case Matched():
          cue = null;
        case HintShown(:final a, :final b):
          hint = (a, b);
          _hintTimer?.cancel();
          _hintTimer = Timer(kHintDuration, () {
            hint = null;
            notifyListeners();
          });
        default:
          break;
      }
    }
    _idleTimer?.cancel();
    if (done) {
      cue = null;
    } else if (cue == null) {
      _idleTimer = Timer(idle, () {
        _showCue();
        notifyListeners();
      });
    }
    notifyListeners();
    _emit(events);
  }

  void _showCue() => cue = cmd.findHint(_game);

  void _clearHint() {
    _hintTimer?.cancel();
    hint = null;
  }

  /// The same feel as a real board (GameController._emit).
  void _emit(List<GameEvent> events) {
    final mismatch = events.any((e) => e is Mismatch);
    for (final e in events) {
      _events.add(e);
      switch (e) {
        case Selected():
          if (!mismatch) haptics.light();
          audio.play(Sfx.select);
        case Deselected():
          audio.play(Sfx.deselect);
        case Matched():
          haptics.medium();
          audio.play(Sfx.match);
        case Mismatch():
          haptics.light();
          audio.play(Sfx.mismatch);
        case Blocked():
          haptics.selectionError();
          audio.play(Sfx.blocked);
        case Shuffled():
          audio.play(Sfx.shuffle);
        case Undone():
          audio.play(Sfx.undo);
        case HintShown():
          audio.play(Sfx.hint);
        case Cleared():
          audio.play(Sfx.clear);
        case Deadlock() || Rejected():
          break;
      }
    }
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _hintTimer?.cancel();
    unawaited(_events.close());
    super.dispose();
  }
}
