import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/repositories/entitlement_repository.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_service.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart';
import 'package:jadewell_flutter_app/state/entitlement_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/state/plus_trial.dart';
import 'package:jadewell_flutter_app/state/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../iap/fakes.dart';
import '../screens/settings/harness.dart' show FakeSession, guestIdentity, testUser;

void main() {
  final t0 = DateTime.utc(2026, 12, 16, 9);
  late DateTime now;
  late FakeBackend backend;
  late FakePurchaseService purchases;
  late RecordingAnalytics analytics;
  late MemoryEntitlementRepository entitlements;
  late FakeAdService ads;

  setUp(() {
    now = t0;
    backend = FakeBackend();
    purchases = FakePurchaseService();
    analytics = RecordingAnalytics();
    entitlements = MemoryEntitlementRepository();
    ads = FakeAdService();
  });

  Future<ProviderContainer> container({
    bool ios = false,
    bool online = true,
    Map<String, Object> prefs = const {},
  }) async {
    final identity = await testIdentity(); // resets SharedPreferences
    SharedPreferences.setMockInitialValues(prefs);
    final sp = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sp),
        plusTrialClockProvider.overrideWithValue(() => now),
        plusTrialViaStoreProvider.overrideWithValue(ios),
        purchaseServiceProvider.overrideWithValue(purchases),
        purchasesApiProvider.overrideWithValue(purchasesApi(backend, identity)),
        analyticsProvider.overrideWithValue(analytics),
        adServiceProvider.overrideWithValue(ads),
        entitlementRepositoryProvider.overrideWithValue(entitlements),
        sessionProvider.overrideWith(
          () => FakeSession(
            online
                ? const BackendSession(identity: guestIdentity, user: testUser)
                : const BackendSession(identity: guestIdentity),
          ),
        ),
      ],
    );
    addTearDown(c.dispose);
    c.listen(entitlementProvider, (_, _) {});
    await c.read(sessionProvider.future);
    return c;
  }

  void serverTrial(DateTime start, {String path = '/purchases/trial'}) => backend.routes[path] = (
    200,
    {
      'entitlements': {
        'remove_ads': false,
        'plus': false,
        'plus_trial_started_at': start.toIso8601String(),
        'plus_trial_ends_at': start.add(const Duration(days: 3)).toIso8601String(),
      },
    },
  );

  test('a fresh install has no trial and may offer one (Android)', () async {
    final c = await container();
    expect(c.read(plusTrialProvider).used, isFalse);
    expect(c.read(plusTrialActiveProvider), isFalse);
    expect(c.read(plusTrialProvider.notifier).canStart(ownsPlus: false, storeHasTrial: false), isTrue);
    expect(c.read(plusTrialProvider.notifier).canStart(ownsPlus: true, storeHasTrial: false), isFalse);
  });

  test('starting turns Plus and no-ads on for 3 days and tells the server', () async {
    serverTrial(t0);
    final c = await container();
    expect(await c.read(plusTrialProvider.notifier).start(), PlusTrialStartResult.started);
    await pumpEventQueue();

    expect(c.read(plusActiveProvider), isTrue);
    expect(c.read(adsOffProvider), isTrue);
    expect(c.read(entitlementProvider).plus, isFalse, reason: 'the trial is not ownership');
    expect(c.read(plusTrialProvider).endsAt, t0.add(const Duration(days: 3)));
    expect(c.read(plusTrialProvider).startUnsynced, isFalse);
    expect(backend.count('/purchases/trial'), 1);
    expect(analytics.names, contains(AnalyticsEvents.plusTrialStart));
    expect(c.read(plusTrialProvider).daysLeft(now), 3);
  });

  test('it ends on time, never starts again, and survives a restart', () async {
    serverTrial(t0);
    final c = await container();
    await c.read(plusTrialProvider.notifier).start();
    await pumpEventQueue();

    now = t0.add(const Duration(days: 3, seconds: 1));
    c.invalidate(plusTrialActiveProvider);
    expect(c.read(plusActiveProvider), isFalse);
    expect(await c.read(plusTrialProvider.notifier).start(), PlusTrialStartResult.notEligible);
    expect(c.read(plusTrialProvider.notifier).canStart(ownsPlus: false, storeHasTrial: true), isFalse);

    // Reload from the device copy.
    final stored = c.read(plusTrialStoreProvider).read();
    expect(stored.startedAt, t0);
    expect(stored.hasEnded(now), isTrue);
  });

  test('it ends on resume when its timer slept with the phone', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    serverTrial(t0);
    final c = await container();
    startPurchases(c);
    await c.read(plusTrialProvider.notifier).start();
    await pumpEventQueue();
    expect(ads.plus && ads.adsRemoved, isTrue);

    now = t0.add(const Duration(days: 3, hours: 1)); // the timer has not fired
    await pumpEventQueue();
    expect(ads.plus, isTrue);
    for (final s in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      WidgetsBinding.instance.handleAppLifecycleStateChanged(s);
    }
    await pumpEventQueue();
    expect(ads.plus || ads.adsRemoved, isFalse);
  });

  test('offline: starts on the device and pushes the start once online', () async {
    final c = await container(online: false);
    await c.read(plusTrialProvider.notifier).start();
    await pumpEventQueue();
    expect(c.read(plusTrialProvider).startUnsynced, isTrue);
    expect(backend.count('/purchases/trial'), 0);
    expect(c.read(plusActiveProvider), isTrue);

    // The server stamped its own (slightly later) time: its clock wins.
    final serverStart = t0.add(const Duration(minutes: 7));
    serverTrial(serverStart);
    (c.read(sessionProvider.notifier) as FakeSession).state = const AsyncData(
      BackendSession(identity: guestIdentity, user: testUser),
    );
    await c.read(plusTrialProvider.notifier).sync();
    expect(c.read(plusTrialProvider).startedAt, serverStart);
    expect(c.read(plusTrialProvider).startUnsynced, isFalse);
  });

  test('a trial used on another device arrives with the account', () async {
    final earlier = t0.subtract(const Duration(days: 1));
    serverTrial(earlier, path: '/purchases/entitlements');
    final c = await container();
    await c.read(plusTrialProvider.notifier).sync();
    expect(c.read(plusTrialProvider).startedAt, earlier);
    expect(c.read(plusTrialProvider).daysLeft(now), 2);
    expect(c.read(plusTrialProvider.notifier).canStart(ownsPlus: false, storeHasTrial: false), isFalse);
  });

  test('iOS: goes through the free trial product; a cancel starts nothing', () async {
    serverTrial(t0);
    final c = await container(ios: true);
    expect(
      c.read(plusTrialProvider.notifier).canStart(ownsPlus: false, storeHasTrial: false),
      isFalse,
      reason: 'no trial product in the App Store yet',
    );

    purchases.trialPurchaseResult = false;
    expect(await c.read(plusTrialProvider.notifier).start(), PlusTrialStartResult.cancelled);
    expect(c.read(plusTrialProvider).used, isFalse);

    purchases.trialPurchaseResult = true;
    expect(await c.read(plusTrialProvider.notifier).start(), PlusTrialStartResult.started);
    expect(purchases.trialPurchases, 2);
  });

  test('Plus owners get no trial', () async {
    await entitlements.grant(EntitlementKind.plus, source: 'test');
    final c = await container();
    await pumpEventQueue();
    expect(await c.read(plusTrialProvider.notifier).start(), PlusTrialStartResult.notEligible);
    expect(c.read(plusTrialProvider).used, isFalse);
  });

  test('the end-of-trial offer: once, only after the end, never for owners', () async {
    serverTrial(t0);
    final c = await container();
    final trial = c.read(plusTrialProvider.notifier);
    expect(trial.shouldOfferAfterEnd(), isFalse);
    await trial.start();
    expect(trial.shouldOfferAfterEnd(), isFalse, reason: 'still running');

    now = t0.add(const Duration(days: 4));
    expect(trial.shouldOfferAfterEnd(), isTrue);
    await trial.markEndOfferShown();
    expect(trial.shouldOfferAfterEnd(), isFalse);
  });
}
