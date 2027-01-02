import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/api/app_release_api.dart';
import 'package:jadewell_flutter_app/data/models/progress.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/platform/store_listing/store_listing_service.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/state/social_providers.dart' show appVersionProvider;
import 'package:jadewell_flutter_app/state/store_listing_controller.dart';
import 'package:jadewell_flutter_app/ui/screens/home/home_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../state/fake_notifications.dart';
import '../../state/store_listing_controller_test.dart' show FakeStore;
import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../meta_checks.dart';
import 'screen_harness.dart';

/// Home's prompt queue, step 0: the "Update available" offer. Play is the
/// [FakeStore]; the update check is switched on (it is off in debug builds).
void main() {
  setUpAll(loadJwFonts);

  late SharedPreferences prefs;
  late FakeNotifications notifications;
  late RecordingAnalytics analytics;

  const available = UpdateCheck(state: UpdateState.available, immediateAllowed: true, flexibleAllowed: true);
  const title = 'Update available';
  const primer = 'Never miss a daily board';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    notifications = FakeNotifications();
    analytics = RecordingAnalytics();
  });

  List<Object?> stages() => [
    for (final e in analytics.events)
      if (e.$1 == 'app_update') e.$2['stage'],
  ];

  /// Home after one clear, so the reminder primer would be next in line.
  Future<void> pump(
    WidgetTester tester,
    FakeStore store, {
    Size size = const Size(390, 844),
    AppRelease? release,
  }) async {
    final repo = MemoryProgressRepository();
    await repo.recordResult(
      GameResult(
        layoutId: 'sprout',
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
      ),
    );
    await pumpScreen(
      tester,
      initial: '/home',
      size: size,
      screens: {'/home': (_) => const HomeScreen()},
      overrides: [
        catalogueRepositoryProvider.overrideWithValue(FakeCatalogueRepository(testCatalogue())),
        progressRepositoryProvider.overrideWithValue(repo),
        statsRepositoryProvider.overrideWithValue(repo),
        dailyProvider.overrideWith(
          (ref) => Stream.value(const DailyStatus(date: '2026-12-15', layoutId: 'lotus', seed: 7)),
        ),
        analyticsProvider.overrideWithValue(analytics),
        adServiceProvider.overrideWithValue(InstantAdService()),
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationServiceProvider.overrideWithValue(notifications),
        storeListingProvider.overrideWithValue(store),
        updateChecksEnabledProvider.overrideWithValue(true),
        appReleaseProvider.overrideWithValue((_) async => release),
        appVersionProvider.overrideWith((_) => '2.1.0 (13)'),
      ],
    );
    await tester.pump();
  }

  /// Past the 900 ms settle delay and the dialog's entrance.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pumpAndSettle();
  }

  testWidgets('an available update opens the offer first; the primer waits', (tester) async {
    final store = FakeStore(available);
    await pump(tester, store);
    await settle(tester);
    expect(find.text(title), findsOneWidget);
    expect(find.textContaining('reopens by itself'), findsOneWidget);
    expect(find.text('Update now'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text(primer), findsNothing);
    expect(stages(), ['offered']);
    expect(store.calls, ['check']); // nothing started before the player answers
  });

  testWidgets("Update now runs Play's full-screen update", (tester) async {
    final store = FakeStore(available);
    await pump(tester, store);
    await settle(tester);
    await tester.tap(find.text('Update now'));
    await tester.pumpAndSettle();
    expect(store.calls, ['check', 'immediate']);
    expect(stages(), ['offered', 'accepted', 'immediate_result']);
    expect(find.text(title), findsNothing);
    expect(find.text(primer), findsNothing); // the update had this visit's turn
  });

  testWidgets('Later snoozes and nothing else asks this visit', (tester) async {
    final store = FakeStore(available);
    await pump(tester, store);
    await settle(tester);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text(title), findsNothing);
    expect(store.calls, ['check']);
    expect(stages(), ['offered', 'snoozed']);
    expect(prefs.getInt(AppUpdateController.snoozeUntilKey), isNotNull);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(primer), findsNothing);
  });

  testWidgets('a tap outside counts as Later', (tester) async {
    final store = FakeStore(available);
    await pump(tester, store);
    await settle(tester);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.text(title), findsNothing);
    expect(stages(), ['offered', 'snoozed']);
  });

  testWidgets("backing out of Play's screen counts as Later", (tester) async {
    final store = FakeStore(available, flow: UpdateFlowResult.declined);
    await pump(tester, store);
    await settle(tester);
    await tester.tap(find.text('Update now'));
    await tester.pumpAndSettle();
    final last = analytics.events.lastWhere((e) => e.$1 == 'app_update').$2;
    expect(last, {'stage': 'immediate_result', 'result': 'userDeniedUpdate'});
    expect(prefs.getInt(AppUpdateController.snoozeUntilKey), isNotNull);
  });

  testWidgets('snoozed: no offer, the primer gets its turn', (tester) async {
    await prefs.setInt(
      AppUpdateController.snoozeUntilKey,
      DateTime.now().add(const Duration(hours: 10)).millisecondsSinceEpoch,
    );
    await pump(tester, FakeStore(available));
    await settle(tester);
    expect(find.text(title), findsNothing);
    expect(find.text(primer), findsOneWidget);
  });

  testWidgets('up to date: no offer, the primer gets its turn', (tester) async {
    await pump(tester, FakeStore(const UpdateCheck(state: UpdateState.upToDate)));
    await settle(tester);
    expect(find.text(title), findsNothing);
    expect(find.text(primer), findsOneWidget);
    expect(stages(), isEmpty);
  });

  testWidgets('a finished download installs on Home without asking', (tester) async {
    final store = FakeStore(const UpdateCheck(state: UpdateState.downloaded));
    await pump(tester, store);
    await settle(tester);
    expect(store.calls, ['check', 'complete']);
    expect(find.text(title), findsNothing);
    expect(stages(), ['auto_completed']);
  });

  group('below the minimum version', () {
    final tooOld = AppRelease(
      latestVersion: '2.2.0',
      minimumVersion: '2.2.0',
      storeUrl: Uri.parse('https://apps.apple.com/app/id1'),
      enabled: true,
    );

    testWidgets('nothing closes the dialog; a store that does not open says so', (tester) async {
      final store = FakeStore(UpdateCheck.unknown, releasePlatform: 'ios')..storeOpens = false;
      await pump(tester, store, release: tooOld);
      await settle(tester);
      expect(find.text('Time to update'), findsOneWidget);
      expect(find.text('Later'), findsNothing);

      await tester.tapAt(const Offset(8, 8));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Time to update'), findsOneWidget);

      await tester.tap(find.text('Update now'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(store.calls, ['store https://apps.apple.com/app/id1']);
      expect(find.textContaining("The store didn't open"), findsOneWidget);
      expect(find.text('Time to update'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });

    for (final c in overflowCases()) {
      testWidgets('${c.tag}: no overflow', (tester) async {
        applyCase(tester, c);
        await pump(tester, FakeStore(UpdateCheck.unknown), size: c.size, release: tooOld);
        await settle(tester);
        expect(find.text(caseL10n(c).updateRequiredTitle), findsOneWidget);
        await expectNoOverflow(tester);
      });
    }
  });

  for (final c in overflowCases()) {
    testWidgets('update offer · ${c.tag}: no overflow', (tester) async {
      applyCase(tester, c);
      final l = caseL10n(c);
      await pump(tester, FakeStore(available), size: c.size);
      await settle(tester);
      expect(find.text(l.updateOfferTitle), findsOneWidget);
      await expectNoOverflow(tester);
      await tester.tap(find.text(l.updateOfferLater));
      await tester.pumpAndSettle();
    });
  }
}
