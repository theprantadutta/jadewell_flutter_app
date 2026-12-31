import 'dart:async';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/diagnostics/error_sink.dart';
import '../../engine/engine.dart';
import '../app_providers.dart' show sharedPreferencesProvider;
import '../platform_providers.dart';
import 'game_clock.dart';
import 'game_view_state.dart';

/// Deals and solver-verifies a board. Overridden in tests with a synchronous
/// dealer.
typedef GameDealer = Future<GameState> Function(Layout layout, int seed, int parMs);

/// Deals on a background isolate so the solver never janks the board entry.
/// An isolate failure falls back to the UI isolate and is reported on [errors].
Future<GameState> dealInBackground(
  Layout layout,
  int seed,
  int parMs, {
  ErrorSink errors = const NoOpErrorSink(),
}) async {
  if (kIsWeb) return GameState.newGame(layout, seed, parMs: parMs);
  try {
    return await Isolate.run(() => GameState.newGame(layout, seed, parMs: parMs));
  } on Object catch (e, st) {
    if (e is DealException) rethrow;
    debugPrint('game: background deal failed ($e), dealing on the UI isolate');
    errors.recordNonFatal(e, st, reason: 'game_deal_isolate');
    return GameState.newGame(layout, seed, parMs: parMs);
  }
}

final gameDealerProvider = Provider<GameDealer>((ref) {
  final errors = ref.watch(crashReporterProvider);
  return (layout, seed, parMs) => dealInBackground(layout, seed, parMs, errors: errors);
});

/// Creates the board clock (tests override with [FakeGameClock]).
final gameClockFactoryProvider = Provider<GameClock Function()>((ref) => StopwatchGameClock.new);

/// Random 32-bit seeds for collection boards (tests override for determinism).
final gameSeedSourceProvider = Provider<int Function()>((ref) {
  final random = Random();
  return () => random.nextInt(1 << 32);
});

/// Extra free hints waiting for the next board ("Head start" reward). The
/// next game controller takes them when its board is ready.
final headStartBonusProvider = NotifierProvider<HeadStartBonusController, int>(HeadStartBonusController.new);

class HeadStartBonusController extends Notifier<int> {
  static const _key = 'head_start_bonus';

  /// Kept on the device: the video was watched, so closing the app before
  /// the next board must not lose it. Null in tests without preferences.
  SharedPreferences? _prefs;

  @override
  int build() {
    try {
      _prefs = ref.read(sharedPreferencesProvider);
    } on Object {
      _prefs = null;
    }
    return _prefs?.getInt(_key) ?? 0;
  }

  void grant(int hints) => _set(state + hints);

  void _set(int hints) {
    state = hints;
    unawaited(_prefs?.setInt(_key, hints));
  }

  /// Returns the pending bonus and clears it.
  int take() {
    final v = state;
    if (v != 0) _set(0);
    return v;
  }
}

/// The player has just finished the first-run tutorial (not skipped it): the
/// starter board then needs no first-move coach. This launch only.
final tutorialFinishedProvider = NotifierProvider<TutorialFinished, bool>(TutorialFinished.new);

class TutorialFinished extends Notifier<bool> {
  @override
  bool build() => false;

  void finish() => state = true;
}

/// The most recent cleared board, read by the cleared screen. Outlives the
/// game controller (which is released when the board is left).
final lastClearedProvider = NotifierProvider<LastClearedController, ClearedResult?>(LastClearedController.new);

class LastClearedController extends Notifier<ClearedResult?> {
  @override
  ClearedResult? build() => null;

  void set(ClearedResult result) => state = result;
}


/// Whether the most recent clear showed an interstitial (set when
/// `AdService.onBoardCleared` completes; reset on every new clear).
final clearInterstitialShownProvider =
    NotifierProvider<ClearInterstitialShown, bool>(ClearInterstitialShown.new);

class ClearInterstitialShown extends Notifier<bool> {
  @override
  bool build() => false;

  // A setter would read oddly at call sites; keep an explicit method.
  // ignore: use_setters_to_change_properties
  void set(bool shown) => state = shown;
}
