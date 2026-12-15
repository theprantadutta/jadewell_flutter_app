import 'package:shared_preferences/shared_preferences.dart';

import 'ad_gate.dart';

/// [AdGateCounters] in SharedPreferences (device-only, never synced: the
/// cadence belongs to this install).
class SharedPrefsAdGateStore implements AdGateStore {
  SharedPrefsAdGateStore(this._prefs);

  final SharedPreferences _prefs;

  static const kCompletedBoards = 'ads.completed_boards';
  static const kBoardsSinceInterstitial = 'ads.boards_since_interstitial';
  static const kLastInterstitialMs = 'ads.last_interstitial_ms';
  static const kLastFullScreenMs = 'ads.last_fullscreen_ms';
  static const kRewardedDay = 'ads.rewarded_day';
  static const kRewardedToday = 'ads.rewarded_today';

  @override
  AdGateCounters read() => AdGateCounters(
        completedBoards: _prefs.getInt(kCompletedBoards) ?? 0,
        boardsSinceInterstitial: _prefs.getInt(kBoardsSinceInterstitial) ?? 0,
        lastInterstitialMs: _prefs.getInt(kLastInterstitialMs),
        lastFullScreenMs: _prefs.getInt(kLastFullScreenMs),
        rewardedDay: _prefs.getInt(kRewardedDay),
        rewardedToday: _prefs.getInt(kRewardedToday) ?? 0,
      );

  @override
  Future<void> write(AdGateCounters c) async {
    await _prefs.setInt(kCompletedBoards, c.completedBoards);
    await _prefs.setInt(kBoardsSinceInterstitial, c.boardsSinceInterstitial);
    await _setOrRemove(kLastInterstitialMs, c.lastInterstitialMs);
    await _setOrRemove(kLastFullScreenMs, c.lastFullScreenMs);
    await _setOrRemove(kRewardedDay, c.rewardedDay);
    await _prefs.setInt(kRewardedToday, c.rewardedToday);
  }

  Future<void> _setOrRemove(String key, int? value) =>
      value == null ? _prefs.remove(key) : _prefs.setInt(key, value);
}
