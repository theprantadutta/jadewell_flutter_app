import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/repositories/entitlement_repository.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/platform/haptics/haptic_service.dart';
import 'package:jadewell_flutter_app/platform/iap/purchase_service.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart' show sharedPreferencesProvider;
import 'package:jadewell_flutter_app/state/entitlement_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/state/plus_trial.dart';
import 'package:jadewell_flutter_app/state/session_controller.dart';
import 'package:jadewell_flutter_app/ui/screens/store/store_controller.dart';
import 'package:jadewell_flutter_app/ui/screens/store/store_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/meta_checks.dart';
import '../screens/settings/harness.dart' show FakeSession, guestIdentity, pumpScreen;
import '../ui/golden_helpers.dart' show loadJwFonts;
import 'fakes.dart';

class _Haptics extends NoOpHaptics {
  int successes = 0;
  @override
  void success() => successes++;
}

void main() {
  setUpAll(loadJwFonts);

  late FakePurchaseService service;
  late MemoryEntitlementRepository entitlements;
  late RecordingAnalytics analytics;
  late _Haptics haptics;

  final t0 = DateTime.utc(2026, 12, 15);
  const removeAdsOwned = Entitlement(removeAds: true, source: 'play');
  const plusOwned = Entitlement(plus: true, source: 'play');
  const onlyPlus = StoreReady(products: {ProductIds.plus: plusProduct});
  const onlyRemoveAds = StoreReady(products: {ProductIds.removeAds: removeAdsProduct});

  Future<void> pump(
    WidgetTester tester,
    StoreStatus status, {
    Entitlement owned = Entitlement.none,
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    String source = 'settings',
    Map<String, Object> prefs = const {},
    bool trialProduct = false,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    final sp = await SharedPreferences.getInstance();
    service = FakePurchaseService(status)..plusTrialAvailable = trialProduct;
    entitlements = MemoryEntitlementRepository(owned);
    analytics = RecordingAnalytics();
    haptics = _Haptics();
    await pumpScreen(
      tester,
      StoreScreen(source: source),
      size: size,
      brightness: brightness,
      overrides: [
        purchaseServiceProvider.overrideWithValue(service),
        entitlementRepositoryProvider.overrideWithValue(entitlements),
        analyticsProvider.overrideWithValue(analytics),
        hapticsProvider.overrideWithValue(haptics),
        sharedPreferencesProvider.overrideWithValue(sp),
        plusTrialViaStoreProvider.overrideWithValue(false),
        sessionProvider.overrideWith(() => FakeSession(const BackendSession(identity: guestIdentity))),
      ],
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> drainToasts(WidgetTester tester) => tester.pump(const Duration(seconds: 4));

  Finder cta() => find.byKey(const ValueKey('store-cta'));
  Finder card(String name) => find.byKey(ValueKey('store-offer-$name'));
  Map<String, Object> params(String event) => analytics.events.lastWhere((e) => e.$1 == event).$2;

  Finder tryPlus() => find.byKey(const ValueKey('store-try-plus'));

  testWidgets('trial: offered under the cards; starting it shows the days left', (tester) async {
    await pump(tester, readyBoth);
    expect(tryPlus(), findsOneWidget);
    await tester.ensureVisible(tryPlus());
    await tester.tap(tryPlus());
    await tester.pump(const Duration(milliseconds: 100));
    expect(tryPlus(), findsNothing);
    expect(find.text('Your Plus trial is on'), findsOneWidget);
    expect(find.textContaining('3 days left'), findsOneWidget);
    expect(analytics.names, contains(AnalyticsEvents.plusTrialStart));
    await drainToasts(tester);
  });

  testWidgets('trial: never offered twice, nor to Plus owners, nor without Plus on sale', (tester) async {
    final used = t0.subtract(const Duration(days: 10)).toIso8601String();
    await pump(tester, readyBoth, prefs: {'jw.plus_trial.started_at': used, 'jw.plus_trial.ends_at': used});
    expect(tryPlus(), findsNothing);

    await pump(tester, onlyRemoveAds);
    expect(tryPlus(), findsNothing);

    await pump(tester, readyBoth, owned: plusOwned);
    expect(tryPlus(), findsNothing);
  });

  testWidgets('ready: value first, two cards with Plus pre-selected, CTA follows the selection', (tester) async {
    await pump(tester, readyBoth);
    expect(find.text('Play without interruptions'), findsOneWidget);
    expect(find.text('Jadewell Plus'), findsNWidgets(2)); // the page and its card
    expect(find.text('Remove ads'), findsOneWidget);
    expect(find.text('Best value'), findsOneWidget);
    expect(find.text(r'$2.99'), findsOneWidget);
    expect(find.text(r'$0.99'), findsOneWidget);
    expect(find.text('Restore purchase'), findsOneWidget);
    expect(find.text('One-time purchase. No subscription, nothing renews.'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
    expect(find.text(r'Get Plus · $2.99'), findsOneWidget);
    expect(params(AnalyticsEvents.iapView), {'source': 'settings', 'state': 'ready'});

    await tester.tap(cta());
    await tester.pump();
    expect(service.bought, [ProductIds.plus]);

    await tester.ensureVisible(card('remove_ads'));
    await tester.pump();
    await tester.tap(card('remove_ads'));
    await tester.pump();
    expect(find.textContaining('Get Plus'), findsNothing);
    expect(find.text(r'Remove ads · $0.99'), findsOneWidget);
    await tester.tap(cta());
    await tester.pump();
    expect(service.bought, [ProductIds.plus, ProductIds.removeAds]);
  });

  testWidgets('fine print links to the terms, privacy and refund policy', (tester) async {
    await pump(tester, readyBoth);
    await tester.scrollUntilVisible(find.text('Refund policy'), 200);
    expect(find.text('Terms of use'), findsOneWidget);
    expect(find.text('Privacy policy'), findsOneWidget);
    await tester.tap(find.text('Refund policy'));
    await tester.pumpAndSettle();
    expect(find.text('route:/legal/refund'), findsOneWidget);
  });

  testWidgets('Not now closes and logs iap_dismiss with the selection', (tester) async {
    await pump(tester, readyBoth, source: 'cleared');
    await tester.ensureVisible(card('remove_ads'));
    await tester.pump();
    await tester.tap(card('remove_ads'));
    await tester.pump();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(params(AnalyticsEvents.iapDismiss), {'source': 'cleared', 'selected': 'remove_ads'});
    expect(params(AnalyticsEvents.iapView), {'source': 'cleared', 'state': 'ready'});
  });

  testWidgets('only one product in the store: only that card', (tester) async {
    await pump(tester, onlyRemoveAds);
    expect(find.text('Jadewell Plus'), findsNothing);
    expect(card('remove_ads'), findsOneWidget);
    await tester.tap(cta());
    await tester.pump();
    expect(service.bought, [ProductIds.removeAds]);
  });

  testWidgets('not available yet: calm card, no price, restore still offered', (tester) async {
    await pump(tester, const StoreProductMissing());
    expect(find.text('Not available yet'), findsOneWidget);
    expect(find.textContaining('Check back soon'), findsOneWidget);
    expect(cta(), findsNothing);
    expect(find.text('Restore purchase'), findsOneWidget);
    expect(params(AnalyticsEvents.iapView), {'source': 'settings', 'state': 'unavailable'});

    service.restoreResult = RestoreOutcome.unavailable;
    await tester.tap(find.text('Restore purchase'));
    await tester.pump();
    await tester.pump();
    expect(find.text("Purchases aren't available right now"), findsOneWidget);
    await drainToasts(tester);
  });

  testWidgets('unavailable store looks the same as a missing product', (tester) async {
    await pump(tester, const StoreUnavailable());
    expect(find.text('Not available yet'), findsOneWidget);
  });

  testWidgets('loading and purchasing show a spinner, verifying says so', (tester) async {
    await pump(tester, const StoreLoading());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(analytics.names, isNot(contains(AnalyticsEvents.iapView)), reason: 'logged once the store answers');

    service.set(const StorePurchasing(ProductIds.plus, products: bothProducts));
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(analytics.names, contains(AnalyticsEvents.iapView));

    service.set(const StoreVerifying(ProductIds.plus, products: bothProducts));
    await tester.pump();
    await tester.pump();
    expect(find.text('Verifying purchase…'), findsOneWidget);
    await tester.tap(find.text('Verifying purchase…'));
    await tester.ensureVisible(card('remove_ads'));
    await tester.pump();
    await tester.tap(card('remove_ads'));
    await tester.pump();
    expect(service.buys, 0, reason: 'busy: nothing buys, the selection is locked');
  });

  testWidgets('pending payment: notice instead of the CTA for that product only', (tester) async {
    await pump(tester, const StoreReady(products: bothProducts, pending: {ProductIds.plus}));
    expect(find.text('Payment pending'), findsNWidgets(2)); // the card badge and the notice
    expect(cta(), findsNothing);
    await tester.ensureVisible(card('remove_ads'));
    await tester.pump();
    await tester.tap(card('remove_ads'));
    await tester.pump();
    expect(cta(), findsOneWidget);
  });

  testWidgets('error with retry', (tester) async {
    await pump(tester, readyBoth);
    service.set(const StoreError('network_error', productId: ProductIds.plus, products: bothProducts));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining("didn't go through"), findsOneWidget);
    expect(find.text(r'Try again · $2.99'), findsOneWidget);
    await tester.tap(cta());
    await tester.pump();
    expect(service.bought, [ProductIds.plus]);
  });

  testWidgets('a fresh Plus purchase celebrates once and thanks', (tester) async {
    await pump(tester, readyBoth);
    service.set(const StorePurchasing(ProductIds.plus, products: bothProducts));
    await tester.pump();
    service.set(const StoreVerifying(ProductIds.plus, products: bothProducts));
    await tester.pump();
    await entitlements.grant(EntitlementKind.plus, source: 'play');
    service.set(const StorePurchased(ProductIds.plus, products: bothProducts));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.text('Plus is on'), findsOneWidget);
    expect(find.text('Thank you! Plus is on'), findsOneWidget);
    expect(find.text('Restore purchase'), findsNothing);
    expect(find.text('Done'), findsOneWidget);
    expect(haptics.successes, 1);
    await drainToasts(tester);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(analytics.names, isNot(contains(AnalyticsEvents.iapDismiss)), reason: 'bought, not dismissed');
  });

  testWidgets('Remove ads owned: Plus is offered as an upgrade that includes it', (tester) async {
    await pump(tester, readyBoth, owned: removeAdsOwned);
    expect(card('remove_ads'), findsNothing);
    expect(card('plus'), findsOneWidget);
    expect(find.text('Upgrade'), findsOneWidget);
    expect(find.text('Includes Remove ads, which you already have'), findsOneWidget);
    await tester.tap(cta());
    await tester.pump();
    expect(service.bought, [ProductIds.plus]);
  });

  testWidgets('Remove ads owned and Plus not on sale: thank-you', (tester) async {
    await pump(tester, onlyRemoveAds, owned: removeAdsOwned);
    expect(find.text('Ads are off'), findsOneWidget);
    expect(cta(), findsNothing);
    expect(haptics.successes, 0);
  });

  testWidgets('Plus owned (restored) shows the thank-you without a celebration', (tester) async {
    await pump(tester, readyBoth, owned: plusOwned);
    expect(find.text('Plus is on'), findsOneWidget);
    expect(find.text(r'$2.99'), findsNothing);
    expect(haptics.successes, 0);
    expect(params(AnalyticsEvents.iapView), {'source': 'settings', 'state': 'owned'});
  });

  group('StoreController.derive', () {
    StoreState derive(StoreStatus s, [Entitlement owned = Entitlement.none]) => StoreController.derive(s, owned: owned);

    test('maps every status', () {
      expect(derive(const StoreLoading()).view, StoreView.loading);
      expect(derive(const StoreUnavailable()).view, StoreView.notAvailable);
      expect(derive(const StoreProductMissing()).view, StoreView.notAvailable);
      expect(derive(readyBoth).view, StoreView.choose);
      expect(derive(readyBoth).offers.map((o) => o.id), [ProductIds.plus, ProductIds.removeAds]);
      expect(derive(onlyPlus).offers.map((o) => o.id), [ProductIds.plus]);
      expect(derive(const StorePurchasing(ProductIds.plus, products: bothProducts)).purchasingId, ProductIds.plus);
      expect(derive(const StoreVerifying(ProductIds.plus, products: bothProducts)).verifyingId, ProductIds.plus);
      expect(derive(const StoreError('e', productId: ProductIds.plus, products: bothProducts)).errorCode, 'e');
      expect(derive(const StoreError('e')).view, StoreView.notAvailable);
    });

    test('the entitlement decides what is for sale, unless that purchase is in flight', () {
      expect(derive(readyBoth, removeAdsOwned).offers.single.upgrade, isTrue);
      expect(derive(readyBoth, plusOwned).view, StoreView.thanks);
      expect(derive(const StoreUnavailable(), removeAdsOwned).view, StoreView.thanks);
      // Granted the moment the store says paid: the card stays while verifying.
      final verifying = derive(const StoreVerifying(ProductIds.plus, products: bothProducts), plusOwned);
      expect(verifying.view, StoreView.choose);
      expect(verifying.offer(ProductIds.plus), isNotNull);
      expect(derive(const StorePurchased(ProductIds.plus, products: bothProducts), plusOwned).restoredOnly, isFalse);
      expect(derive(readyBoth, plusOwned).restoredOnly, isTrue);
      expect(
        derive(StoreReady(products: bothProducts, pending: {ProductIds.removeAds}))
            .offer(ProductIds.removeAds)!
            .pending,
        isTrue,
      );
    });
  });

  final states = <String, (StoreStatus, Entitlement)>{
    'ready': (readyBoth, Entitlement.none),
    'error': (const StoreError('network_error', productId: ProductIds.plus, products: bothProducts), Entitlement.none),
    'pending': (const StoreReady(products: bothProducts, pending: {ProductIds.plus}), Entitlement.none),
    'not_available': (const StoreUnavailable(), Entitlement.none),
    'upgrade': (readyBoth, removeAdsOwned),
    'plus_owned': (readyBoth, Entitlement(plus: true, plusVerifiedAt: t0)),
  };
  for (final c in overflowCases(themes: false)) {
    testWidgets('store layout · ${c.tag}: no overflow', (tester) async {
      applyCase(tester, c);
      for (final b in Brightness.values) {
        for (final st in states.values) {
          await resetApp(tester);
          await pump(tester, st.$1, owned: st.$2, size: c.size, brightness: b);
          await tester.pump(const Duration(milliseconds: 400));
          await expectNoOverflow(tester);
        }
        // With the free trial running.
        final now = DateTime.now().toUtc();
        await resetApp(tester);
        await pump(
          tester,
          readyBoth,
          prefs: {
            'jw.plus_trial.started_at': now.toIso8601String(),
            'jw.plus_trial.ends_at': now.add(const Duration(days: 3)).toIso8601String(),
          },
          size: c.size,
          brightness: b,
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(caseL10n(c).plusTrialActiveTitle), findsOneWidget);
        await expectNoOverflow(tester);
      }
    });
  }
  for (final b in Brightness.values) {
    testWidgets('store shots ${b.name}', skip: !shotsEnabled, (tester) async {
      for (final st in states.entries) {
        await resetApp(tester);
        await pump(tester, st.value.$1, owned: st.value.$2, brightness: b);
        await tester.pump(const Duration(milliseconds: 400));
        await maybeShot(tester, 'store_${st.key}_${b.name}', depth: 2, settle: false);
      }
    });
  }
}
