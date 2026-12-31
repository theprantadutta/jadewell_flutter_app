import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/catalogue.dart';
import 'package:jadewell_flutter_app/data/models/progress.dart';
import 'package:jadewell_flutter_app/data/repositories/asset_catalogue_repository.dart';
import 'package:jadewell_flutter_app/data/repositories/repositories.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_service.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/ui/screens/daily/countdown.dart';
import 'package:jadewell_flutter_app/ui/screens/daily/daily_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/daily/daily_top_three.dart';
import 'package:jadewell_flutter_app/ui/screens/home/layout_labels.dart' show formatClock;
import 'package:material_ui/material_ui.dart' show Brightness, Size, ValueKey;
import 'package:shared_preferences/shared_preferences.dart';

import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../home/screen_harness.dart';
import '../meta_checks.dart';

late Catalogue _real;

void main() {
  setUpAll(() async {
    await loadJwFonts();
    _real = await AssetCatalogueRepository().load();
  });

  group('countdown', () {
    test('formats H:MM:SS with unpadded hours', () {
      expect(formatCountdown(const Duration(hours: 1, minutes: 15, seconds: 7)), '1:15:07');
      expect(formatCountdown(const Duration(hours: 23, minutes: 59, seconds: 59)), '23:59:59');
      expect(formatCountdown(const Duration(seconds: 5)), '0:00:05');
      expect(formatCountdown(const Duration(seconds: -3)), '0:00:00');
    });

    test('counts down to the next UTC midnight', () {
      expect(
        untilNextUtcMidnight(DateTime.utc(2026, 11, 15, 22, 44, 53)),
        const Duration(hours: 1, minutes: 15, seconds: 7),
      );
      expect(untilNextUtcMidnight(DateTime.utc(2026, 12, 31)), const Duration(days: 1));
      // A local time is converted first.
      final local = DateTime.utc(2026, 11, 15, 12).toLocal();
      expect(untilNextUtcMidnight(local), const Duration(hours: 12));
    });

    test('best-time clock format', () {
      expect(formatClock(228000), '3:48');
      expect(formatClock(662000), '11:02');
      expect(formatClock(3723000), '1:02:03');
    });
  });

  Future<void> pumpDaily(
    WidgetTester tester,
    DailyStatus status, {
    List<DailyTopEntry> top = const [],
    Future<List<DailyTopEntry>> Function()? loadTop,
    _FakeDailyRepository? repo,
    InstantAdService? ads,
    RecordingAnalytics? analytics,
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    Catalogue? catalogue,
    SharedPreferences? prefs,
    bool settle = true,
  }) async {
    if (prefs == null) SharedPreferences.setMockInitialValues({});
    final p = prefs ?? await SharedPreferences.getInstance();
    await pumpScreen(
      tester,
      initial: '/daily',
      size: size,
      brightness: brightness,
      screens: {'/daily': (_) => const DailyScreen()},
      overrides: [
        catalogueRepositoryProvider.overrideWithValue(FakeCatalogueRepository(catalogue ?? testCatalogue())),
        dailyProvider.overrideWith((ref) => Stream.value(status)),
        dailyTopThreeProvider.overrideWith((ref) => loadTop?.call() ?? Future.value(top)),
        dailyRepositoryProvider.overrideWith((ref) async => repo ?? _FakeDailyRepository(null)),
        adServiceProvider.overrideWithValue(ads ?? InstantAdService()),
        analyticsProvider.overrideWithValue(analytics ?? RecordingAnalytics()),
        sharedPreferencesProvider.overrideWithValue(p),
      ],
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('not yet played: play button, streak and the empty top-3 row', (tester) async {
    await pumpDaily(
      tester,
      const DailyStatus(
        date: '2026-11-15',
        layoutId: 'lotus',
        seed: 1,
        streak: 5,
        weekDone: [true, true, true, true, true, false, false],
      ),
    );
    expect(find.text('Lotus'), findsOneWidget);
    expect(find.text('SUNDAY · NOVEMBER 15'), findsOneWidget);
    expect(find.text('14 tiles · Medium · same deal for everyone'), findsOneWidget);
    expect(find.text('5 days'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Sunday')), findsWidgets); // today's bead
    expect(find.text('Be the first today'), findsOneWidget);
    expect(find.text("Play today's board"), findsOneWidget);
    await tester.tap(find.text("Play today's board"));
    await tester.pumpAndSettle();
    expect(find.text('route:/daily/play'), findsOneWidget);
  });

  const plain = DailyStatus(date: '2026-11-15', layoutId: 'lotus', seed: 1);

  testWidgets('top three still loading: never "Be the first today"', (tester) async {
    final gate = Completer<List<DailyTopEntry>>();
    await pumpDaily(tester, plain, loadTop: () => gate.future, settle: false);
    expect(find.text('Be the first today'), findsNothing);
    gate.complete(const []);
    await tester.pumpAndSettle();
    expect(find.text('Be the first today'), findsOneWidget);
  });

  for (final (offline, title) in [(true, "You're offline"), (false, 'Leaderboard')]) {
    testWidgets('top three failed (offline: $offline): says so and offers a retry', (tester) async {
      await pumpDaily(tester, plain, loadTop: () async => throw DailyTopThreeUnavailable(offline: offline));
      expect(find.text('Be the first today'), findsNothing);
      expect(find.text(title), findsOneWidget);
      expect(find.byKey(const ValueKey('daily-top-retry')), findsOneWidget);
    });
  }

  testWidgets('cleared today: time, stars and the unranked replay', (tester) async {
    await pumpDaily(
      tester,
      const DailyStatus(
        date: '2026-11-15',
        layoutId: 'lotus',
        seed: 1,
        firstClearMs: 298000,
        firstClearStars: 3,
        streak: 1,
      ),
      top: const [DailyTopEntry(rank: 1, name: 'Mira K.', timeMs: 298000)],
    );
    expect(find.text('Cleared in 4:58'), findsOneWidget);
    expect(find.text('Play again (unranked)'), findsOneWidget);
    expect(find.text('Mira K.'), findsOneWidget);
    expect(find.text('1 day'), findsOneWidget);
  });

  testWidgets('streak repair offer: rewarded ad repairs and logs', (tester) async {
    final repo = _FakeDailyRepository(const StreakRepairOffer(restoredStreak: 6, missedDate: '2026-11-14'));
    final ads = InstantAdService();
    final analytics = RecordingAnalytics();
    await pumpDaily(
      tester,
      const DailyStatus(date: '2026-11-15', layoutId: 'lotus', seed: 1),
      repo: repo,
      ads: ads,
      analytics: analytics,
    );
    expect(find.text('Keep your 6-day streak?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('streak-repair-watch')));
    await tester.pumpAndSettle();
    expect(ads.shown, [RewardedPlacement.streakRepair]);
    expect(repo.repairs, 1);
    expect(analytics.names, contains(AnalyticsEvents.streakRepaired));
    expect(analytics.events.where((e) => e.$1 == AnalyticsEvents.rewardOffer).map((e) => e.$2), [
      {'kind': 'streak_repair', 'result': 'shown'},
      {'kind': 'streak_repair', 'result': 'accepted'},
    ]);
    expect(analytics.events.firstWhere((e) => e.$1 == AnalyticsEvents.streakLost).$2, {'streak': 6});
    expect(find.text('Keep your 6-day streak?'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('streak repair with Plus: no video wording, logged as plus', (tester) async {
    final repo = _FakeDailyRepository(const StreakRepairOffer(restoredStreak: 6, missedDate: '2026-11-14'));
    final analytics = RecordingAnalytics();
    await pumpDaily(
      tester,
      const DailyStatus(date: '2026-11-15', layoutId: 'lotus', seed: 1),
      repo: repo,
      ads: InstantAdService(plus: true),
      analytics: analytics,
    );
    expect(find.text('You missed a day. Plus bridges it, no video needed.'), findsOneWidget);
    expect(find.text('Keep it'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('streak-repair-watch')));
    await tester.pumpAndSettle();
    expect(repo.repairs, 1);
    expect(analytics.events.where((e) => e.$1 == AnalyticsEvents.rewardOffer).last.$2, {
      'kind': 'streak_repair',
      'result': 'plus',
    });
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('streak repair: no reward, no repair', (tester) async {
    final repo = _FakeDailyRepository(const StreakRepairOffer(restoredStreak: 3, missedDate: '2026-11-14'));
    final analytics = RecordingAnalytics();
    SharedPreferences.setMockInitialValues({'streak_lost_logged': '2026-11-14'}); // already counted
    await pumpDaily(
      tester,
      const DailyStatus(date: '2026-11-15', layoutId: 'lotus', seed: 1),
      repo: repo,
      ads: InstantAdService(reward: false),
      analytics: analytics,
      prefs: await SharedPreferences.getInstance(),
    );
    await tester.tap(find.byKey(const ValueKey('streak-repair-watch')));
    await tester.pumpAndSettle();
    expect(repo.repairs, 0);
    expect(analytics.names, isNot(contains(AnalyticsEvents.streakLost)));
    expect(analytics.events.where((e) => e.$1 == AnalyticsEvents.rewardOffer).map((e) => e.$2), [
      {'kind': 'streak_repair', 'result': 'unavailable'},
    ]);
    expect(find.text('Keep your 3-day streak?'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  const week = DailyStatus(
    date: '2026-11-15',
    layoutId: 'lotus',
    seed: 1,
    streak: 5,
    weekDone: [true, true, true, true, true, false, false],
  );
  const top3 = [
    DailyTopEntry(rank: 1, name: 'Mira K.', timeMs: 298000),
    DailyTopEntry(rank: 2, name: 'tilewhisper', timeMs: 311000),
    DailyTopEntry(rank: 3, name: 'Kofi A.', timeMs: 326000),
  ];
  for (final c in overflowCases()) {
    testWidgets('daily layout · ${c.tag}: no overflow', (tester) async {
      applyCase(tester, c);
      await pumpDaily(
        tester,
        week,
        top: top3,
        size: c.size,
        catalogue: _real,
        repo: _FakeDailyRepository(const StreakRepairOffer(restoredStreak: 12, missedDate: '2026-11-14')),
      );
      await expectNoOverflow(tester);
      await resetApp(tester);
      await pumpDaily(
        tester,
        const DailyStatus(
          date: '2026-11-15',
          layoutId: 'lotus',
          seed: 1,
          firstClearMs: 3725000,
          firstClearStars: 3,
          streak: 1,
        ),
        size: c.size,
        catalogue: _real,
      );
      await expectNoOverflow(tester);
      await tester.pumpAndSettle(const Duration(seconds: 3));
    });
  }

  for (final b in Brightness.values) {
    testWidgets('daily shot ${b.name}', skip: !shotsEnabled, (tester) async {
      await pumpDaily(tester, week, top: top3, catalogue: _real, brightness: b);
      await maybeShot(tester, 'daily_${b.name}');
    });
  }
}

class _FakeDailyRepository implements DailyRepository {
  _FakeDailyRepository(this._offer);

  StreakRepairOffer? _offer;
  int repairs = 0;
  final _offers = StreamController<StreakRepairOffer?>.broadcast();

  @override
  Stream<DailyStatus> watchToday() => const Stream.empty();

  @override
  Stream<StreakRepairOffer?> watchRepairOffer() async* {
    yield _offer;
    yield* _offers.stream;
  }

  @override
  Future<bool> canRepairStreak() async => _offer != null;

  @override
  Future<bool> repairStreak() async {
    if (_offer == null) return false;
    repairs++;
    _offer = null;
    _offers.add(null);
    return true;
  }
}
