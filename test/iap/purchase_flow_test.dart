import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/api/api_result.dart';
import 'package:jadewell_flutter_app/data/api/install_identity.dart';
import 'package:jadewell_flutter_app/data/api/purchases_api.dart';
import 'package:jadewell_flutter_app/data/repositories/entitlement_repository.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/platform/iap/pending_verifications.dart';
import 'package:jadewell_flutter_app/platform/iap/purchase_service.dart';
import 'package:jadewell_flutter_app/platform/iap/purchase_service_impl.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InstallIdentity identity;
  setUpAll(() async => identity = await testIdentity());

  final t0 = DateTime.utc(2026, 11, 16, 9);
  late DateTime now;
  late FakeStore store;
  late FakeBackend backend;
  late MemoryEntitlementRepository entitlements;
  late MemoryPendingVerificationStore pending;
  late RecordingAnalytics analytics;
  late bool hasSession;
  late List<StoreStatus> statuses;

  PurchaseServiceImpl build({String platform = 'android'}) {
    store = FakeStore(platform: platform);
    final service = PurchaseServiceImpl(
      store: store,
      entitlements: entitlements,
      api: purchasesApi(backend, identity),
      pending: pending,
      analytics: analytics,
      hasSession: () => hasSession,
      clock: () => now,
      resumeCancelGrace: const Duration(milliseconds: 20),
    );
    service.status.listen(statuses.add);
    addTearDown(service.dispose);
    return service;
  }

  setUp(() {
    now = t0;
    backend = FakeBackend();
    entitlements = MemoryEntitlementRepository();
    pending = MemoryPendingVerificationStore();
    analytics = RecordingAnalytics();
    hasSession = true;
    statuses = [];
  });

  Future<void> settle() => pumpEventQueue(times: 50);

  group('store availability', () {
    test('ready with both localized prices from the store', () async {
      final s = build();
      store.price = '0,99 €';
      await s.init();
      expect(s.current, isA<StoreReady>());
      expect(s.current.priceOf(ProductIds.removeAds), '0,99 €');
      expect(s.current.priceOf(ProductIds.plus), r'$2.99');
    });

    test('only one product in the store: that one is sold, the other is not', () async {
      final s = build();
      store.price = null;
      await s.init();
      expect(s.current, isA<StoreReady>());
      expect(s.current.products.keys, [ProductIds.plus]);
      await s.buy(ProductIds.removeAds);
      expect(store.requested, isEmpty);
      await s.buy(ProductIds.plus);
      expect(store.requested, [ProductIds.plus]);
    });

    test('product not in the store yet → productMissing, buying does nothing', () async {
      final s = build();
      store.price = null;
      store.plusPrice = null;
      await s.init();
      expect(s.current, isA<StoreProductMissing>());
      await s.buy(ProductIds.removeAds);
      expect(store.requested, isEmpty);
      expect(analytics.names, isNot(contains(AnalyticsEvents.iapStart)));
    });

    test('store-unavailable errors are recognised (breadcrumbs, not non-fatals)', () {
      expect(PurchaseServiceImpl.isStoreUnavailable(TimeoutException('x')), isTrue);
      expect(
        PurchaseServiceImpl.isStoreUnavailable(
          Exception('PurchaseError: [service-disconnected]: Store service is not connected'),
        ),
        isTrue,
      );
      expect(PurchaseServiceImpl.isStoreUnavailable(Exception('Failed to fetch products [query-product]')), isTrue);
      expect(PurchaseServiceImpl.isStoreUnavailable(StateError('not a store purchase')), isFalse);
    });

    test('no billing → unavailable; a connect that throws is unavailable too', () async {
      var s = build();
      store.connects = false;
      await s.init();
      expect(s.current, isA<StoreUnavailable>());

      s = build();
      store.connectError = Exception('billing service unavailable');
      await s.init();
      expect(s.current, isA<StoreUnavailable>());
      expect(await s.restore(), RestoreOutcome.unavailable);
    });

    test('a product created later is picked up on resume', () async {
      final s = build();
      store.price = null;
      store.plusPrice = null;
      await s.init();
      expect(s.current, isA<StoreProductMissing>());
      store.price = r'$0.99';
      await s.reconcile();
      expect(s.current, isA<StoreReady>());
    });
  });

  group('purchase', () {
    test('success: purchasing → verifying → purchased; verified, then finished', () async {
      final s = build();
      backend.verifyReturns('verified');
      await s.init();
      await s.buy(ProductIds.removeAds);
      expect(s.current, isA<StorePurchasing>());

      store.emit(androidPurchase(at: t0));
      await settle();

      expect(statuses.whereType<StoreVerifying>(), isNotEmpty);
      expect(s.current, isA<StorePurchased>().having((p) => p.restored, 'restored', false));
      final e = await entitlements.read();
      expect(e.removeAds, isTrue);
      expect(e.verifiedAt, now);
      expect(store.finished, ['tok-1']);
      expect(pending.entries, isEmpty);
      expect(backend.lastBody('/purchases/verify'), {
        'platform': 'android',
        'product_id': 'com.pranta.jadewell.remove_ads',
        'purchase_token': 'tok-1',
        'transaction_id': null,
        'signed_transaction': null,
        'price_micros': 990000,
        'currency': 'USD',
      });
      expect(analytics.names, containsAllInOrder([AnalyticsEvents.iapStart, AnalyticsEvents.iapSuccess]));
      expect(analytics.events.firstWhere((e) => e.$1 == AnalyticsEvents.iapStart).$2, {'product': 'remove_ads'});
      expect(analytics.events.firstWhere((e) => e.$1 == AnalyticsEvents.iapSuccess).$2, {
        'product': 'remove_ads',
        'verified': 1,
        'value': 0.99,
        'currency': 'USD',
      });
    });

    test('iOS sends the transaction id and signed transaction', () async {
      final s = build(platform: 'ios');
      backend.verifyReturns('verified');
      await s.init();
      await s.buy(ProductIds.removeAds);
      store.emit(iosPurchase());
      await settle();
      expect(backend.lastBody('/purchases/verify'), {
        'platform': 'ios',
        'product_id': 'com.pranta.jadewell.remove_ads',
        'purchase_token': null,
        'transaction_id': '2000001',
        'signed_transaction': 'jws.2000001',
        'price_micros': 990000,
        'currency': 'USD',
      });
      expect(store.finished, ['2000001']);
    });

    test('404 (backend not deployed): granted locally, verify later, acknowledged by the 2-day deadline', () async {
      final s = build(); // no /purchases/verify route → 404
      await s.init();
      await s.buy(ProductIds.removeAds);
      final purchase = androidPurchase(at: t0);
      store.emit(purchase);
      await settle();

      expect(s.current, isA<StorePurchased>());
      expect((await entitlements.read()).removeAds, isTrue);
      expect((await entitlements.read()).isVerifiedFor(EntitlementKind.removeAds), isFalse);
      expect(store.finished, isEmpty, reason: 'not acknowledged before verification');
      expect(pending.entries.single.key, 'tok-1');
      expect(pending.entries.single.purchasedAt, t0);

      // A day later, still 404: still unacknowledged, still granted.
      store.owned = [purchase];
      now = t0.add(const Duration(days: 1));
      await s.reconcile();
      expect(store.finished, isEmpty);
      expect((await entitlements.read()).removeAds, isTrue);

      // Two days after the purchase: acknowledge so Play doesn't refund it.
      now = t0.add(const Duration(days: 2, minutes: 1));
      await s.reconcile();
      expect(store.finished, ['tok-1']);
      expect(pending.entries.single.acknowledged, isTrue);
      expect(pending.entries.single.attempts, greaterThanOrEqualTo(3));

      // The backend ships: next resume verifies and clears the queue.
      backend.verifyReturns('verified');
      store.owned = [androidPurchase(at: t0, acknowledged: true)];
      await s.reconcile();
      expect((await entitlements.read()).isVerifiedFor(EntitlementKind.removeAds), isTrue);
      expect(pending.entries, isEmpty);
      expect(store.finished, ['tok-1'], reason: 'already acknowledged, not again');
    });

    test('offline / no session counts as later, without a request', () async {
      final s = build();
      hasSession = false;
      await s.init();
      await s.buy(ProductIds.removeAds);
      store.emit(androidPurchase(at: t0));
      await settle();
      expect(backend.count('/purchases/verify'), 0);
      expect((await entitlements.read()).removeAds, isTrue);
      expect(pending.entries, hasLength(1));

      // Session comes online: the queue drains.
      hasSession = true;
      backend.verifyReturns('verified');
      backend.routes['/purchases/entitlements'] = (
        200,
        {
          'entitlements': {'remove_ads': false},
        },
      );
      await s.onSessionChanged('user-1');
      expect(pending.entries, isEmpty);
      expect((await entitlements.read()).isVerifiedFor(EntitlementKind.removeAds), isTrue);
    });

    test('pending payment: shown, nothing granted or finished until PURCHASED', () async {
      final s = build();
      backend.verifyReturns('verified');
      await s.init();
      await s.buy(ProductIds.removeAds);
      store.emit(androidPurchase(state: StorePurchaseState.pending));
      await settle();

      expect(s.current, isA<StoreReady>());
      expect(s.current.pending, {ProductIds.removeAds});
      expect(pending.pendingPayments.keys, [ProductIds.removeAds], reason: 'remembered across restarts');
      expect((await entitlements.read()).removeAds, isFalse);
      expect(store.finished, isEmpty);
      expect(analytics.names, contains(AnalyticsEvents.iapPending));

      store.emit(androidPurchase());
      await settle();
      expect((await entitlements.read()).removeAds, isTrue);
      expect(s.current, isA<StorePurchased>().having((p) => p.restored, 'restored', false));
      expect(s.current.pending, isEmpty);
      expect(pending.pendingPayments, isEmpty);
    });

    test('a pending payment survives a restart, and Play dropping it clears it', () async {
      pending.pendingPayments = {ProductIds.plus: t0};
      var s = build();
      store.owned = [androidPurchase(productId: ProductIds.plus, state: StorePurchaseState.pending, at: t0)];
      await s.init();
      expect(s.current.pending, {ProductIds.plus}, reason: 'Play still lists it as pending');

      // Next launch: Play no longer lists it (cancelled): forgotten.
      await s.dispose();
      s = build();
      await s.init();
      expect(s.current.pending, isEmpty);
      expect(pending.pendingPayments, isEmpty);
    });

    test('a remembered pending payment expires after 3 days (iOS Ask to Buy is never listed)', () async {
      pending.pendingPayments = {ProductIds.plus: t0};
      final s = build(platform: 'ios');
      await s.init();
      expect(s.current.pending, {ProductIds.plus});
      now = t0.add(const Duration(days: 3, minutes: 1));
      await s.reconcile();
      expect(s.current.pending, isEmpty);
    });

    test('cancel is silent: back to ready, nothing granted', () async {
      final s = build();
      await s.init();
      store.onRequest = (_) => throw const StoreFailure(StoreErrorKind.cancelled, code: 'user_cancelled');
      await s.buy(ProductIds.removeAds);
      await settle();
      expect(s.current, isA<StoreReady>());
      expect(statuses.whereType<StoreError>(), isEmpty);
      expect((await entitlements.read()).removeAds, isFalse);
      expect(analytics.names, contains(AnalyticsEvents.iapCancel));

      // The same cancel arriving on the error stream too is ignored.
      store.fail(const StoreFailure(StoreErrorKind.cancelled));
      await settle();
      expect(analytics.names.where((n) => n == AnalyticsEvents.iapCancel), hasLength(1));
    });

    test('a store error shows error with retry and logs the code only', () async {
      final s = build();
      await s.init();
      await s.buy(ProductIds.removeAds);
      store.fail(const StoreFailure(StoreErrorKind.other, code: 'network_error'));
      await settle();
      expect(s.current, isA<StoreError>().having((e) => e.productId, 'productId', ProductIds.removeAds));
      expect(s.current.priceOf(ProductIds.removeAds), r'$0.99');
      expect(analytics.events.last.$1, AnalyticsEvents.iapError);
      expect(analytics.events.last.$2, {'code': 'network_error', 'product': 'remove_ads'});
    });

    test('already owned is treated as a restore', () async {
      final s = build();
      backend.verifyReturns('verified');
      await s.init();
      store.owned = [androidPurchase(acknowledged: true)];
      store.onRequest = (_) => throw const StoreFailure(StoreErrorKind.alreadyOwned, code: 'already_owned');
      await s.buy(ProductIds.removeAds);
      await settle();
      expect((await entitlements.read()).removeAds, isTrue);
      expect(s.current, isA<StorePurchased>().having((p) => p.restored, 'restored', true));
      expect(statuses.whereType<StoreError>(), isEmpty);
    });

    test('invalid receipt: revoked, left unacknowledged on Android (Play refunds it)', () async {
      final s = build();
      backend.verifyReturns('invalid', removeAds: false);
      await s.init();
      await s.buy(ProductIds.removeAds);
      store.emit(androidPurchase());
      await settle();
      expect((await entitlements.read()).removeAds, isFalse);
      expect(store.finished, isEmpty);
      expect(pending.entries, isEmpty);
      expect(s.current, isA<StoreError>().having((e) => e.code, 'code', 'invalid'));
    });

    test('invalid receipt on iOS is finished so StoreKit stops replaying it', () async {
      final s = build(platform: 'ios');
      backend.verifyReturns('invalid', removeAds: false);
      await s.init();
      await s.buy(ProductIds.removeAds);
      store.emit(iosPurchase());
      await settle();
      expect((await entitlements.read()).removeAds, isFalse);
      expect(store.finished, ['2000001']);
    });

    test('refunded revokes even a verified entitlement', () async {
      final s = build();
      await entitlements.markVerified(EntitlementKind.removeAds, at: t0);
      await pending.save([
        PendingVerification(
          receipt: const PurchaseReceipt(platform: 'android', productId: ProductIds.removeAds, purchaseToken: 'tok-1'),
          purchasedAt: t0,
        ),
      ]);
      backend.verifyReturns('refunded', removeAds: false);
      await s.init();
      expect((await entitlements.read()).removeAds, isFalse);
      expect(pending.entries, isEmpty);
    });

    test('resume with no store event clears a stuck purchasing spinner', () async {
      final s = build();
      await s.init();
      await s.buy(ProductIds.removeAds);
      expect(s.current, isA<StorePurchasing>());
      await s.reconcile();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(s.current, isA<StoreReady>());
    });
  });

  group('restore and sign-in', () {
    test('restore with nothing owned asks the backend, then says nothing to restore', () async {
      final s = build();
      backend.routes['/purchases/restore'] = (
        200,
        {
          'entitlements': {'remove_ads': false},
        },
      );
      await s.init();
      expect(await s.restore(), RestoreOutcome.nothingToRestore);
      expect(store.syncs, 1);
      expect(backend.lastBody('/purchases/restore'), {'platform': 'android', 'purchases': <Object>[]});
      expect(analytics.names, contains(AnalyticsEvents.iapRestore));
    });

    test('restore finds the store purchase, verifies and finishes it', () async {
      final s = build();
      backend.verifyReturns('verified');
      await s.init();
      store.owned = [androidPurchase()];
      expect(await s.restore(), RestoreOutcome.restored);
      expect((await entitlements.read()).isVerifiedFor(EntitlementKind.removeAds), isTrue);
      expect((await entitlements.read()).source, 'server');
      expect(store.finished, ['tok-1']);
      expect(s.current, isA<StorePurchased>().having((p) => p.restored, 'restored', true));
    });

    test('restore on a new platform comes from the account', () async {
      final s = build(platform: 'ios');
      backend.routes['/purchases/restore'] = (
        200,
        {
          'entitlements': {'remove_ads': true, 'plus': true},
        },
      );
      await s.init();
      expect(await s.restore(), RestoreOutcome.restored);
      final e = await entitlements.read();
      expect(e.plus, isTrue);
      expect(e.adsRemoved, isTrue);
    });

    test('signing in merges the account entitlements; 404 changes nothing', () async {
      final s = build();
      await s.init();
      await s.onSessionChanged('user-1'); // 404
      expect((await entitlements.read()).removeAds, isFalse);

      backend.routes['/purchases/entitlements'] = (
        200,
        {
          'entitlements': {'remove_ads': true},
        },
      );
      await s.onSessionChanged('user-2');
      expect((await entitlements.read()).removeAds, isTrue);
      expect((await entitlements.read()).isVerifiedFor(EntitlementKind.removeAds), isTrue);

      // Same user again: no second fetch.
      final before = backend.count('/purchases/entitlements');
      await s.onSessionChanged('user-2');
      expect(backend.count('/purchases/entitlements'), before);
    });

    test('a replayed, verified, acknowledged purchase costs no request', () async {
      final s = build();
      await entitlements.markVerified(EntitlementKind.removeAds, at: t0);
      await s.init();
      store.owned = [androidPurchase(acknowledged: true)];
      await s.reconcile();
      expect(backend.count('/purchases/verify'), 0);
      expect(store.finished, isEmpty);
    });
  });

  group('a purchase bound to another account (reinstall, new phone, account switch)', () {
    test('409: Plus stays, is finished, and nothing is left queued; again on every resume', () async {
      final s = build();
      backend.routes['/purchases/verify'] = (409, {'error': 'This purchase is already linked to another account'});
      backend.routes['/purchases/entitlements'] = (
        200,
        {
          'entitlements': {'remove_ads': false, 'plus': false},
        },
      );
      store.owned = [androidPurchase(productId: ProductIds.plus, token: 'tok-plus', at: t0)];
      await s.init();
      expect((await entitlements.read()).plus, isTrue);
      expect(store.finished, ['tok-plus'], reason: 'or Play refunds it after 3 days');
      expect(pending.entries, isEmpty);

      // The new guest owns nothing on the server; the store account still does.
      await s.onSessionChanged('new-guest');
      await s.reconcile();
      expect((await entitlements.read()).plus, isTrue);
      expect(await s.restore(), RestoreOutcome.restored);
      expect(statuses.whereType<StoreError>(), isEmpty);
    });

    test('pending (the server today): Plus stays; a refund seen later takes it away', () async {
      final s = build();
      backend.verifyReturns('pending', removeAds: false);
      store.owned = [androidPurchase(productId: ProductIds.plus, token: 'tok-plus', acknowledged: true, at: t0)];
      await s.init();
      expect((await entitlements.read()).plus, isTrue);
      expect(pending.entries.single.key, 'tok-plus');

      // Refunded: Play stops listing it, the server knows from the webhook.
      store.owned = [];
      backend.verifyReturns('refunded', removeAds: false);
      await s.reconcile();
      expect((await entitlements.read()).adsRemoved, isFalse);
      expect(pending.entries, isEmpty);
    });

    test('a stray 403 keeps the purchase and asks again later', () async {
      final s = build();
      backend.routes['/purchases/verify'] = (403, null);
      store.owned = [androidPurchase(at: t0)];
      await s.init();
      expect((await entitlements.read()).removeAds, isTrue);
      expect(pending.entries, hasLength(1));
    });

    test('switching accounts while a reconcile runs: it runs again, nothing is lost', () async {
      final s = build();
      await s.init();
      await entitlements.markVerified(EntitlementKind.removeAds, at: t0); // under the old account
      store.owned = [androidPurchase(acknowledged: true, at: t0)];
      backend.verifyReturns('pending', removeAds: false);
      backend.routes['/purchases/entitlements'] = (
        200,
        {
          'entitlements': {'remove_ads': false},
        },
      );

      // The resume's run is past the entitlement check when the switch lands.
      final hold = Completer<void>();
      var held = false;
      store.beforeOwned = () async {
        if (held) return;
        held = true;
        await hold.future;
      };
      final resume = s.reconcile();
      await settle();
      final switched = s.onSessionChanged('other-account');
      await settle();
      expect((await entitlements.read()).removeAds, isTrue, reason: 'never off, not even for a moment');
      store.owned = [
        androidPurchase(acknowledged: true, at: t0),
        androidPurchase(productId: ProductIds.plus, token: 'tok-plus', acknowledged: true, at: t0),
      ];
      hold.complete();
      await switched;
      await resume;
      final e = await entitlements.read();
      expect(e.removeAds, isTrue);
      expect(e.plus, isTrue, reason: 'only the second run could see this one');
    });
  });

  group('a refund is noticed on resume', () {
    final plusPurchase = androidPurchase(productId: ProductIds.plus, token: 'tok-plus', acknowledged: true, at: t0);
    late List<Entitlement> seen;

    void account({bool removeAds = false, bool plus = false, int status = 200}) =>
        backend.routes['/purchases/entitlements'] = (
          status,
          {
            'entitlements': {'remove_ads': removeAds || plus, 'plus': plus},
          },
        );

    /// A running app whose account owns Plus, verified; [listed] by the store too.
    Future<PurchaseServiceImpl> ownsPlus({bool listed = true}) async {
      final s = build();
      if (listed) store.owned = [plusPurchase];
      backend.verifyReturns('verified', plus: true);
      account(plus: true);
      await s.init();
      await s.onSessionChanged('user-1');
      expect((await entitlements.read()).isVerifiedFor(EntitlementKind.plus), isTrue);
      seen = [];
      final sub = entitlements.watch().listen(seen.add);
      addTearDown(sub.cancel);
      await settle();
      now = now.add(const Duration(minutes: 11));
      return s;
    }

    int asked() => backend.count('/purchases/entitlements');

    test('the store no longer lists it: gone on the next resume', () async {
      final s = await ownsPlus();
      store.owned = [];
      account();
      await s.reconcile();
      expect((await entitlements.read()).adsRemoved, isFalse);
      expect(s.current, isA<StoreReady>());
    });

    test('the store still lists it (refunded without taking it back): gone, and not granted again', () async {
      final s = await ownsPlus();
      account();
      backend.verifyReturns('refunded', removeAds: false);
      await s.reconcile();
      expect((await entitlements.read()).plus, isFalse);

      seen.clear();
      await s.reconcile();
      hasSession = false; // offline: the verdict stands
      await s.reconcile();
      await settle();
      expect(seen.where((e) => e.plus), isEmpty, reason: 'no flash of Plus on a resume');

      hasSession = true;
      backend.verifyReturns('verified', plus: true); // the refund was reversed
      await s.reconcile();
      expect((await entitlements.read()).plus, isTrue);
    });

    test('it belongs to another account: it never goes off, and stays queued for a later refund', () async {
      final s = await ownsPlus();
      account(); // the new account has nothing
      backend.verifyReturns('pending', removeAds: false);
      await s.onSessionChanged('user-2');
      now = now.add(const Duration(minutes: 11));
      await s.reconcile();
      await settle();
      expect(seen.every((e) => e.plus), isTrue);
      expect(pending.entries, hasLength(1));

      backend.verifyReturns('refunded', removeAds: false);
      await s.reconcile();
      expect((await entitlements.read()).plus, isFalse);
    });

    test('quick app switches ask once per 10 minutes', () async {
      final s = await ownsPlus();
      final before = asked();
      await s.reconcile();
      await s.reconcile();
      now = now.add(const Duration(minutes: 9));
      await s.reconcile();
      expect(asked(), before + 1);
      now = now.add(const Duration(minutes: 2));
      await s.reconcile();
      expect(asked(), before + 2);
    });

    test('an error changes nothing and is asked again on the next resume', () async {
      final s = await ownsPlus(listed: false);
      account(status: 503);
      final before = asked();
      await s.reconcile();
      expect((await entitlements.read()).plus, isTrue);
      account();
      await s.reconcile();
      expect(asked(), before + 2);
      expect((await entitlements.read()).plus, isFalse);
    });

    test('no session: not asked', () async {
      final s = await ownsPlus();
      final before = asked();
      hasSession = false;
      await s.reconcile();
      expect(asked(), before);
      expect((await entitlements.read()).plus, isTrue);
    });

    test('the store cannot be read: nothing is taken away until it can', () async {
      final s = await ownsPlus(listed: false);
      account();
      store.connects = false;
      await s.reconcile();
      expect((await entitlements.read()).plus, isTrue);
      store.connects = true;
      await s.reconcile();
      expect((await entitlements.read()).plus, isFalse);
    });

    test('a product bought on another platform arrives on resume', () async {
      final s = build();
      account();
      await s.init();
      await s.onSessionChanged('user-1');
      account(plus: true);
      now = now.add(const Duration(minutes: 11));
      await s.reconcile();
      expect((await entitlements.read()).isVerifiedFor(EntitlementKind.plus), isTrue);
    });

    test('a purchase in progress is untouched', () async {
      final s = build();
      account();
      backend.verifyReturns('verified', plus: true);
      await s.init();
      await s.onSessionChanged('user-1');
      now = now.add(const Duration(minutes: 11));
      final before = asked();
      await s.buy(ProductIds.plus);
      await s.reconcile();
      expect(asked(), before);
      expect(s.current, isA<StorePurchasing>());
      store.emit(plusPurchase);
      await settle();
      expect((await entitlements.read()).plus, isTrue);
    });

    test('a purchase that lands while the answer is on its way is kept', () async {
      final s = build();
      account();
      backend.verifyReturns('verified', plus: true);
      await s.init();
      await s.onSessionChanged('user-1');
      now = now.add(const Duration(minutes: 11));
      // The account's (old) answer is in, then the purchase completes.
      store.beforeOwned = () async {
        store.beforeOwned = null;
        store.emit(plusPurchase);
        await settle();
      };
      await s.reconcile();
      expect((await entitlements.read()).plus, isTrue);
    });
  });

  group('the billing service drops while the app is alive', () {
    test('buying reopens the connection', () async {
      final s = build();
      await s.init();
      store.dropped = true;
      await s.buy(ProductIds.plus);
      expect(store.requested, [ProductIds.plus]);
      expect(s.current, isA<StorePurchasing>());
    });

    test('while it stays down: an error with the prices kept, and Try again works once it is back', () async {
      final s = build();
      await s.init();
      store
        ..dropped = true
        ..connects = false;
      await s.buy(ProductIds.plus);
      expect(s.current, isA<StoreError>().having((e) => e.productId, 'productId', ProductIds.plus));
      expect(s.current.priceOf(ProductIds.plus), r'$2.99');
      expect(store.requested, isEmpty);

      store.connects = true;
      await s.buy(ProductIds.plus);
      expect(store.requested, [ProductIds.plus]);
    });

    test('resume and restore reopen it too', () async {
      final s = build();
      backend.verifyReturns('verified');
      await s.init();
      store
        ..dropped = true
        ..owned = [androidPurchase()];
      await s.reconcile();
      expect((await entitlements.read()).removeAds, isTrue);
      store.dropped = true;
      expect(await s.restore(), RestoreOutcome.restored);
    });

    test('a resume with nothing new leaves the error on screen', () async {
      final s = build();
      await s.init();
      await s.buy(ProductIds.plus);
      store.fail(const StoreFailure(StoreErrorKind.other, code: 'network_error'));
      await settle();
      await s.reconcile();
      expect(s.current, isA<StoreError>());
    });

    test('two quick taps open one sheet', () async {
      final s = build();
      await s.init();
      await Future.wait([s.buy(ProductIds.plus), s.buy(ProductIds.plus)]);
      expect(store.requested, [ProductIds.plus]);
    });
  });

  group('plus', () {
    test('buying Plus: verified with its own price, granted as Plus (which removes ads)', () async {
      final s = build();
      backend.verifyReturns('verified', plus: true);
      await s.init();
      await s.buy(ProductIds.plus);
      expect(s.current, isA<StorePurchasing>().having((p) => p.productId, 'productId', ProductIds.plus));
      store.emit(androidPurchase(productId: ProductIds.plus, token: 'tok-plus', at: t0));
      await settle();

      final e = await entitlements.read();
      expect(e.plus, isTrue);
      expect(e.removeAds, isFalse);
      expect(e.adsRemoved, isTrue);
      expect(e.isVerifiedFor(EntitlementKind.plus), isTrue);
      expect(store.finished, ['tok-plus']);
      expect(s.current, isA<StorePurchased>().having((p) => p.productId, 'productId', ProductIds.plus));
      expect(backend.lastBody('/purchases/verify')!['product_id'], ProductIds.plus);
      expect(backend.lastBody('/purchases/verify')!['price_micros'], 2990000);
      expect(analytics.events.firstWhere((e) => e.$1 == AnalyticsEvents.iapSuccess).$2, {
        'product': 'plus',
        'verified': 1,
        'value': 2.99,
        'currency': 'USD',
      });
    });

    test('owning Remove ads still allows buying Plus; owning Plus blocks both', () async {
      final s = build();
      await entitlements.markVerified(EntitlementKind.removeAds, at: t0);
      await s.init();
      await s.buy(ProductIds.removeAds);
      expect(store.requested, isEmpty, reason: 'already owned');
      await s.buy(ProductIds.plus);
      expect(store.requested, [ProductIds.plus]);
      store.fail(const StoreFailure(StoreErrorKind.cancelled, productId: ProductIds.plus));
      await settle();
      expect(analytics.events.lastWhere((e) => e.$1 == AnalyticsEvents.iapCancel).$2, {'product': 'plus'});

      await entitlements.markVerified(EntitlementKind.plus, at: t0);
      await s.buy(ProductIds.plus);
      await s.buy(ProductIds.removeAds);
      expect(store.requested, [ProductIds.plus]);
    });

    test('an invalid Plus receipt revokes Plus only', () async {
      final s = build();
      await entitlements.markVerified(EntitlementKind.removeAds, at: t0);
      backend.verifyReturns('invalid');
      await s.init();
      await s.buy(ProductIds.plus);
      store.emit(androidPurchase(productId: ProductIds.plus, token: 'tok-plus'));
      await settle();
      final e = await entitlements.read();
      expect(e.plus, isFalse);
      expect(e.removeAds, isTrue);
      expect(s.current, isA<StoreError>().having((e) => e.productId, 'productId', ProductIds.plus));
    });

    test('restore picks up both products', () async {
      final s = build();
      backend.verifyReturns('verified');
      await s.init();
      store.owned = [androidPurchase(token: 'tok-1'), androidPurchase(productId: ProductIds.plus, token: 'tok-plus')];
      expect(await s.restore(), RestoreOutcome.restored);
      final e = await entitlements.read();
      expect(e.removeAds && e.plus, isTrue);
      expect(store.finished, containsAll(['tok-1', 'tok-plus']));
    });

    test('signing in merges Plus from the account', () async {
      final s = build();
      backend.routes['/purchases/entitlements'] = (
        200,
        {
          'entitlements': {'remove_ads': true, 'plus': true},
        },
      );
      await s.init();
      await s.onSessionChanged('user-1');
      final e = await entitlements.read();
      expect(e.plus, isTrue);
      expect(e.isVerifiedFor(EntitlementKind.plus), isTrue);
    });

    test('a queued Plus receipt (verify later) is retried and verified as Plus', () async {
      final s = build(); // 404
      await s.init();
      await s.buy(ProductIds.plus);
      store.emit(androidPurchase(productId: ProductIds.plus, token: 'tok-plus', at: t0));
      await settle();
      expect((await entitlements.read()).plus, isTrue);
      expect(pending.entries.single.receipt.priceMicros, 2990000);

      backend.verifyReturns('verified', plus: true);
      store.owned = [];
      await s.reconcile();
      expect((await entitlements.read()).isVerifiedFor(EntitlementKind.plus), isTrue);
      expect(pending.entries, isEmpty);
    });
  });

  group('classify', () {
    ApiResult<VerifyResponse> failed(ApiFailure f, int code) => ApiResult.failed(f, statusCode: code);

    test('no failed answer revokes a paid product; 409 is owned elsewhere', () {
      expect(PurchaseServiceImpl.classify(failed(ApiFailure.validation, 404)), VerifyOutcome.later);
      expect(PurchaseServiceImpl.classify(failed(ApiFailure.serverUnavailable, 503)), VerifyOutcome.later);
      expect(PurchaseServiceImpl.classify(failed(ApiFailure.offlineOrTransport, 0)), VerifyOutcome.later);
      expect(PurchaseServiceImpl.classify(failed(ApiFailure.unauthorized, 401)), VerifyOutcome.later);
      expect(PurchaseServiceImpl.classify(failed(ApiFailure.badResponse, 200)), VerifyOutcome.later);
      expect(PurchaseServiceImpl.classify(failed(ApiFailure.validation, 422)), VerifyOutcome.later);
      expect(PurchaseServiceImpl.classify(failed(ApiFailure.forbidden, 403)), VerifyOutcome.later);
      expect(PurchaseServiceImpl.classify(failed(ApiFailure.validation, 409)), VerifyOutcome.boundElsewhere);
    });

    test('server states', () {
      ApiResult<VerifyResponse> ok(String state) =>
          ApiResult.success(VerifyResponse.fromJson({'valid': state == 'verified', 'state': state}));
      expect(PurchaseServiceImpl.classify(ok('verified')), VerifyOutcome.verified);
      expect(PurchaseServiceImpl.classify(ok('pending')), VerifyOutcome.later);
      expect(PurchaseServiceImpl.classify(ok('refunded')), VerifyOutcome.refunded);
      expect(PurchaseServiceImpl.classify(ok('invalid')), VerifyOutcome.invalid);
    });
  });
}
