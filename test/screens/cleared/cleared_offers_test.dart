import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show SizedBox, ValueKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/progress.dart';
import 'package:jadewell_flutter_app/data/repositories/asset_catalogue_repository.dart';
import 'package:jadewell_flutter_app/data/repositories/repositories.dart';
import 'package:jadewell_flutter_app/engine/engine.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_service.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/platform/iap/purchase_service.dart';
import 'package:jadewell_flutter_app/platform/store_listing/store_listing_service.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/entitlement_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_view_state.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/state/store_listing_controller.dart';
import 'package:jadewell_flutter_app/ui/screens/cleared/cleared_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../iap/fakes.dart' show FakePurchaseService, readyBoth;
import '../../state/fake_notifications.dart';
import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../settings/harness.dart';

/// Serves `assets/` from disk so the real catalogue loads.
class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());
}

const _result = ClearedResult(
  layoutId: 'turtle',
  layoutName: 'Turtle',
  chapterId: 'c1',
  chapterName: 'Garden',
  tileCount: 144,
  isDaily: false,
  stats: ClearStats(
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

class _Cleared extends LastClearedController {
  @override
  ClearedResult? build() => _result;
}

/// A review prompter that always asks (or never does).
class _Review extends ReviewPrompter {
  _Review(this.asks, SharedPreferences prefs)
      : super(store: const NoOpStoreListing(), prefs: () => prefs, stats: () async => const PlayerStats());

  final bool asks;
  int calls = 0;

  @override
  Future<bool> maybeAskAfterClear({required int stars}) async {
    calls++;
    return asks;
  }
}

class _Stats implements StatsRepository {
  _Stats(this.stats);

  final PlayerStats stats;

  @override
  Stream<PlayerStats> watch() => Stream.value(stats);
}

void main() {
  setUpAll(loadJwFonts);

  late SharedPreferences prefs;
  late FakeNotifications notifications;
  late RecordingAnalytics analytics;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    // Reminders already allowed: the cleared-screen reminder primer
    // (cleared_next_up_test.dart) stays out of these offers.
    notifications = FakeNotifications(permitted: true);
    analytics = RecordingAnalytics();
  });

  Future<_Review> pump(
    WidgetTester tester, {
    bool reviewAsks = false,
    int boardsCleared = 1,
    Size size = const Size(390, 844),
    AdService? ads,
    StoreStatus store = const StoreUnavailable(),
  }) async {
    final review = _Review(reviewAsks, prefs);
    await pumpScreen(
      tester,
      const ClearedScreen(layoutId: 'turtle'),
      size: size,
      overrides: [
        catalogueRepositoryProvider.overrideWithValue(AssetCatalogueRepository(bundle: _DiskBundle())),
        lastClearedProvider.overrideWith(_Cleared.new),
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationServiceProvider.overrideWithValue(notifications),
        analyticsProvider.overrideWithValue(analytics),
        reviewPrompterProvider.overrideWithValue(review),
        statsRepositoryProvider.overrideWithValue(_Stats(PlayerStats(gamesPlayed: boardsCleared, boardsCleared: boardsCleared))),
        if (ads != null) adServiceProvider.overrideWithValue(ads),
        purchaseServiceProvider.overrideWithValue(FakePurchaseService(store)),
      ],
    );
    return review;
  }

  /// Runs the cleared beat sheet to its end plus the 400 ms pause.
  Future<void> finishBeats(WidgetTester tester) async {
    for (var t = 0; t < 5500; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  const primer = 'Never miss a daily board';

  testWidgets('reminders on: no reminder ask; the head-start offer follows the beats', (tester) async {
    await pump(tester);
    await finishBeats(tester);
    expect(find.text(primer), findsNothing);
    expect(find.text('Head start'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await finishBeats(tester);
    expect(notifications.requests, 0);
    expect(analytics.events.where((e) => e.$1 == 'reminder_prompt'), isEmpty);
  });

  testWidgets('never stacked with the review sheet', (tester) async {
    final review = await pump(tester, reviewAsks: true, boardsCleared: 3);
    await finishBeats(tester);
    expect(review.calls, 1);
    expect(find.text('Head start'), findsNothing);
    expect(find.text(primer), findsNothing);
  });

  testWidgets('never after an interstitial', (tester) async {
    await pump(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(ClearedScreen)));
    container.read(clearInterstitialShownProvider.notifier).set(true);
    await finishBeats(tester);
    expect(find.text('Head start'), findsNothing);
    expect(find.text(primer), findsNothing);
  });

  List<Map<String, Object>> offers() =>
      [for (final e in analytics.events) if (e.$1 == AnalyticsEvents.rewardOffer) e.$2];

  testWidgets('head start logs reward_offer shown, then declined on Skip', (tester) async {
    await pump(tester);
    await finishBeats(tester);
    await tester.tap(find.text('Skip'));
    await finishBeats(tester);
    expect(offers(), [
      {'layout_id': 'turtle', 'kind': 'head_start', 'result': 'shown'},
      {'layout_id': 'turtle', 'kind': 'head_start', 'result': 'declined'},
    ]);
  });

  testWidgets('Plus: head start is a free perk, no countdown, no video', (tester) async {
    final ads = FakeAdService(adsRemoved: true, plus: true);
    await pump(tester, ads: ads);
    await finishBeats(tester);
    expect(find.text('Head start'), findsOneWidget);
    expect(find.text('+2 hints on your next board, included with Plus'), findsOneWidget);
    await tester.tap(find.text('Take it'));
    await finishBeats(tester);
    expect(ads.plusGrants, [RewardedInterstitialPlacement.headStart]);
    final container = ProviderScope.containerOf(tester.element(find.byType(ClearedScreen)));
    expect(container.read(headStartBonusProvider), 2);
    expect(offers().last, {'layout_id': 'turtle', 'kind': 'head_start', 'result': 'plus'});
  });

  testWidgets('Remove ads alone: no head start', (tester) async {
    await pump(tester, ads: FakeAdService(adsRemoved: true));
    await finishBeats(tester);
    expect(find.text('Head start'), findsNothing);
  });

  group('"No more ads" link', () {
    const link = ValueKey('cleared-no-more-ads');

    Future<void> clearWithInterstitial(WidgetTester tester, {int boardsCleared = 9}) async {
      await pump(tester, boardsCleared: boardsCleared, store: readyBoth);
      final container = ProviderScope.containerOf(tester.element(find.byType(ClearedScreen)));
      container.read(clearInterstitialShownProvider.notifier).set(true);
      await finishBeats(tester);
    }

    testWidgets('after an interstitial: a quiet link to the store, once per day', (tester) async {
      await clearWithInterstitial(tester);
      expect(find.byKey(link), findsOneWidget);
      expect(find.text('No more ads'), findsOneWidget);
      await tester.ensureVisible(find.byKey(link));
      await tester.tap(find.byKey(link));
      await tester.pumpAndSettle();
      expect(find.text('route:/store'), findsOneWidget);

      // Same day, another interstitial: not again.
      await tester.pumpWidget(const SizedBox.shrink());
      await clearWithInterstitial(tester);
      expect(find.byKey(link), findsNothing);
    });

    testWidgets('never without an interstitial, in the first 5 boards, or with nothing on sale', (tester) async {
      await pump(tester, boardsCleared: 9, store: readyBoth);
      await finishBeats(tester);
      expect(find.byKey(link), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await clearWithInterstitial(tester, boardsCleared: 5);
      expect(find.byKey(link), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await pump(tester, boardsCleared: 9);
      ProviderScope.containerOf(tester.element(find.byType(ClearedScreen)))
          .read(clearInterstitialShownProvider.notifier)
          .set(true);
      await finishBeats(tester);
      expect(find.byKey(link), findsNothing);
    });
  });
}
