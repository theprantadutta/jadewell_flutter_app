import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_activity.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_gate.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_gate_store_impl.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_service.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_service_impl.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _min = 60 * 1000;
final _t0 = DateTime(2026, 12, 15, 10).millisecondsSinceEpoch; // local 10:00

AdGateCounters _boards(int n) {
  var c = const AdGateCounters();
  for (var i = 0; i < n; i++) {
    c = c.boardCompleted();
  }
  return c;
}

AdDecision _resume({bool boardActive = false}) => AdGate.evaluate(AdGateContext(
      trigger: AdTrigger.appResumed,
      nowMs: _t0,
      counters: _boards(10),
      backgroundedAtMs: _t0 - 60 * _min,
      boardActive: boardActive,
    ));

class _Recorder implements AnalyticsService {
  final events = <(String, Map<String, Object>)>[];
  @override
  Future<void> log(String event, [Map<String, Object> params = const {}]) async => events.add((event, params));
  @override
  Future<void> screen(String name) async {}
  @override
  Future<void> setUserProperty(String name, String? value) async {}
}

void main() {
  test('an ad that failed for lack of a connection is told apart', () {
    // As the Galaxy A24 reports it with wifi and mobile data off.
    expect(
      isOfflineLoadError(
        0,
        'Error while connecting to ad server: Unable to resolve host "googleads.g.doubleclick.net": '
        'No address associated with hostname',
      ),
      isTrue,
    );
    expect(isOfflineLoadError(2, 'Network error'), isTrue);
    expect(isOfflineLoadError(3, 'No fill.'), isFalse);
  });

  group('app open never covers a board', () {
    test('a board on screen blocks it, logged as board_active', () {
      expect(_resume().format, AdFormat.appOpen);
      expect(_resume(boardActive: true), (format: null, reason: AdGateReason.boardActive));
    });
  });

  group('opt-in rewarded caps', () {
    String? cap({bool boardScoped = true, int board = 0, AdGateCounters counters = const AdGateCounters(), int? now}) =>
        AdGate.rewardedCap(boardScoped: boardScoped, shownThisBoard: board, counters: counters, nowMs: now ?? _t0);

    test('3 hints + shuffles per board attempt', () {
      expect(cap(board: 2), isNull);
      expect(cap(board: 3), 'board');
      // Other placements (unlock, streak repair, head start) are not board-scoped.
      expect(cap(boardScoped: false, board: 3), isNull);
    });

    test('20 a day over every placement, reset at local midnight', () {
      var c = const AdGateCounters();
      for (var i = 0; i < 19; i++) {
        c = c.rewardedShown(_t0 + i * _min);
      }
      expect(c.rewardedOn(_t0), 19);
      expect(cap(boardScoped: false, counters: c), isNull);
      c = c.rewardedShown(_t0 + 30 * _min);
      expect(cap(boardScoped: false, counters: c), 'day');
      expect(cap(counters: c), 'day');
      final tomorrow = DateTime(2026, 12, 16, 0, 1).millisecondsSinceEpoch;
      expect(c.rewardedOn(tomorrow), 0);
      expect(cap(boardScoped: false, counters: c, now: tomorrow), isNull);
      expect(c.rewardedShown(tomorrow).rewardedToday, 1);
    });

    test('a rewarded ad counts as a full-screen ad; other counters carry the day count', () {
      final c = _boards(4).rewardedShown(_t0);
      expect(c.lastFullScreenMs, _t0);
      expect(c.completedBoards, 4);
      expect(c.boardCompleted().rewardedToday, 1);
      expect(c.interstitialShown(_t0 + _min).rewardedToday, 1);
      expect(c.fullScreenShown(_t0 + _min).rewardedDay, AdGate.dayKey(_t0));
    });

    test('the day count survives a restart (SharedPreferences)', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = SharedPrefsAdGateStore(prefs);
      final c = _boards(2).rewardedShown(_t0).rewardedShown(_t0 + _min);
      await store.write(c);
      expect(SharedPrefsAdGateStore(prefs).read(), c);
    });

    test('a capped request returns false at once and is logged', () async {
      var c = const AdGateCounters();
      for (var i = 0; i < 20; i++) {
        c = c.rewardedShown(_t0);
      }
      final analytics = _Recorder();
      final ads = AdServiceImpl(
        store: MemoryAdGateStore(c),
        analytics: analytics,
        clock: () => _t0 + _min,
        activity: AdActivity(),
      );
      addTearDown(ads.dispose);
      expect(ads.boardHelpLimit, RewardResult.dayLimit);
      expect(await ads.showRewarded(RewardedPlacement.hint), RewardResult.dayLimit);
      expect(await ads.showRewardedInterstitial(RewardedInterstitialPlacement.headStart), RewardResult.dayLimit);
      await Future<void>.delayed(Duration.zero);
      bool has(String name, Map<String, Object> params) =>
          analytics.events.any((e) => e.$1 == name && mapEquals(e.$2, params));
      expect(has(AnalyticsEvents.adGate, {'trigger': 'opt_in', 'reason': 'cap', 'scope': 'day', 'placement': 'hint'}), isTrue);
      expect(has(AnalyticsEvents.adUnavailable, {'placement': 'hint', 'reason': 'capped'}), isTrue);
      expect(has(AnalyticsEvents.adUnavailable, {'placement': 'head_start', 'reason': 'capped'}), isTrue);
    });
  });

  group('Jadewell Plus', () {
    test('every placement grants at once, past the day cap; hints + shuffles keep the board cap', () async {
      var c = const AdGateCounters();
      for (var i = 0; i < 20; i++) {
        c = c.rewardedShown(_t0); // the day cap is used up
      }
      final analytics = _Recorder();
      final ads = AdServiceImpl(
        store: MemoryAdGateStore(c),
        analytics: analytics,
        clock: () => _t0 + _min,
        activity: AdActivity(),
      )..setPlus(true);
      addTearDown(ads.dispose);
      expect(ads.plus, isTrue);
      expect(await ads.showRewarded(RewardedPlacement.unlockLayout), RewardResult.earned);
      expect(await ads.showRewarded(RewardedPlacement.streakRepair), RewardResult.earned);
      expect(await ads.showRewardedInterstitial(RewardedInterstitialPlacement.headStart), RewardResult.earned);
      expect(await ads.showRewardedInterstitial(RewardedInterstitialPlacement.secondChance), RewardResult.earned);

      ads.onBoardStarted();
      expect(ads.boardHelpLimit, isNull);
      for (var i = 0; i < 3; i++) {
        expect(await ads.showRewarded(i.isEven ? RewardedPlacement.hint : RewardedPlacement.shuffle), RewardResult.earned);
      }
      expect(ads.boardHelpLimit, RewardResult.boardLimit);
      expect(await ads.showRewarded(RewardedPlacement.hint), RewardResult.boardLimit, reason: 'same 3 per board as with videos');
      ads.onBoardStarted();
      expect(await ads.showRewarded(RewardedPlacement.hint), RewardResult.earned, reason: 'a new board attempt resets it');

      await Future<void>.delayed(Duration.zero);
      expect(analytics.events.where((e) => e.$1 == AnalyticsEvents.adShown), isEmpty);
      expect(
        analytics.events.where((e) => e.$1 == AnalyticsEvents.adGate).map((e) => e.$2['scope']),
        ['board'],
      );
    });
  });

  group('AdActivity', () {
    test('phases, dismissals and board screens', () {
      final a = AdActivity();
      var notified = 0;
      a.addListener(() => notified++);
      a.pending();
      expect(a.holdsTaps, isFalse);
      a.imminent();
      expect(a.holdsTaps, isTrue);
      a.showing();
      a.dismissed();
      expect(a.phase, AdPhase.idle);
      expect(a.dismissals, 1);
      a.cancelled(); // already idle: no change
      expect(notified, 4);
      a
        ..boardScreenEntered()
        ..boardScreenEntered();
      expect(a.boardOnScreen, isTrue);
      a.boardScreenLeft();
      expect(a.boardOnScreen, isTrue);
      a.boardScreenLeft();
      expect(a.boardOnScreen, isFalse);
      a.boardScreenLeft(); // never negative
      a.boardScreenEntered();
      expect(a.boardOnScreen, isTrue);
    });
  });

  test('analytics names stay within GA4 limits', () {
    for (final e in const [
      AnalyticsEvents.adShowFailed,
      AnalyticsEvents.adUnavailable,
      AnalyticsEvents.adDismissedNoReward,
      AnalyticsEvents.adConsent,
    ]) {
      expect(e.length, lessThanOrEqualTo(40));
      expect(e, matches(RegExp(r'^[a-z][a-z0-9_]*$')));
    }
  });
}
