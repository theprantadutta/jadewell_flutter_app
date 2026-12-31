import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;

import '../../data/api/api_result.dart';
import '../../data/api/purchases_api.dart';
import '../../data/diagnostics/error_sink.dart';
import '../../data/repositories/entitlement_repository.dart';
import '../analytics/analytics_service.dart';
import 'pending_verifications.dart';
import 'purchase_service.dart';

/// What the backend's answer means for one receipt.
@visibleForTesting
enum VerifyOutcome {
  /// Confirmed: mark verified, then finish the store transaction.
  verified,

  /// Not now (offline, 404 while the endpoint isn't deployed, 5xx, no
  /// session, any other failed answer, payment still clearing server-side,
  /// or bound to another account of this player): keep the local grant,
  /// queue the receipt, retry later.
  later,

  /// 409 (servers before 2027): the purchase is real but bound to another of
  /// the player's accounts (a reinstall or a new phone starts a new guest).
  /// The store account owns it: keep the grant, finish it, stop asking.
  boundElsewhere,

  /// The store refunded it: revoke.
  refunded,

  /// The server said `state: invalid`: revoke an unverified grant; on Android
  /// leave it unacknowledged so Play refunds it.
  invalid,
}

/// Remove ads and Jadewell Plus on top of a [StoreAdapter]
/// (flutter_inapp_purchase in the app, a fake in tests). The flow, in
/// OpenIAP's order, the same for both products:
///
///  1. listeners are attached, THEN the store connection is opened (StoreKit
///     replays unfinished transactions the moment it connects);
///  2. both products are fetched for their localized prices — none (not
///     created in the console yet) or no billing → "Not available yet"; one
///     of them → only that one is sold;
///  3. a purchase is requested; the outcome arrives on the listeners;
///  4. a purchase the store reports PURCHASED is granted locally at once
///     (the player paid), then verified by our backend (with the price the
///     store showed, for the backend's revenue figures);
///  5. the store transaction is finished only after the backend verified
///     it — or, when the backend can't be reached / answers 404, at the
///     latest [acknowledgeDeadline] after the purchase, so Play's 3-day
///     auto-refund never hits a real purchase we merely failed to verify.
///     See docs/IAP.md for the trade-off.
///
/// PENDING purchases (cash, carrier billing, parental approval) are never
/// granted or finished; the store re-reports them as PURCHASED once paid.
/// Which products have a pending payment is persisted, so "Payment pending"
/// survives a restart.
class PurchaseServiceImpl implements PurchaseService {
  PurchaseServiceImpl({
    required this._store,
    required this._entitlements,
    required this._api,
    required this._pending,
    this._analytics = const NoOpAnalytics(),
    bool Function()? hasSession,
    String? Function()? accountId,
    DateTime Function()? clock,
    this.acknowledgeDeadline = const Duration(days: 2),
    this.pendingPaymentExpiry = const Duration(days: 3),
    this.storeTimeout = const Duration(seconds: 10),
    this.resumeCancelGrace = const Duration(seconds: 3),
    this.entitlementRefresh = const Duration(minutes: 10),
    this.errors = const NoOpErrorSink(),
  }) : _hasSession = hasSession ?? (() => true),
       _accountId = accountId ?? (() => null),
       _clock = clock ?? DateTime.now;

  final StoreAdapter _store;
  final EntitlementRepository _entitlements;
  final PurchasesApi _api;
  final PendingVerificationStore _pending;
  final AnalyticsService _analytics;
  final bool Function() _hasSession;
  final String? Function() _accountId;
  final DateTime Function() _clock;

  /// Force-acknowledge an unverifiable purchase this long after it was made
  /// (Play auto-refunds unacknowledged purchases after 3 days).
  final Duration acknowledgeDeadline;

  /// A remembered pending payment is forgotten after this long without
  /// news (Play cancels uncleared cash payments within days; Apple's Ask to
  /// Buy requests expire after 24 h). Android also forgets it as soon as
  /// the store stops reporting it.
  final Duration pendingPaymentExpiry;
  final Duration storeTimeout;

  /// After resume, how long to wait for a real purchase event before
  /// treating a still-open purchase as a silent cancel.
  final Duration resumeCancelGrace;

  /// A reconcile asks the backend for the account's entitlements at most this
  /// often (a refund must show without restarting the app).
  final Duration entitlementRefresh;

  /// Caught failures become non-fatals (`iap_*`), store notes breadcrumbs.
  final ErrorSink errors;

  final _statusController = StreamController<StoreStatus>.broadcast();
  StoreStatus _status = const StoreLoading();
  StreamSubscription<StorePurchase>? _purchaseSub;
  StreamSubscription<StoreFailure>? _failureSub;

  bool _listening = false;
  bool _connected = false;
  Map<String, StoreProduct> _products = const {};

  /// iOS: the free trial product (docs/IAP.md, "Plus trial"), kept apart from
  /// [_products]: it is not an entitlement and never shows as an offer.
  StoreProduct? _trialProduct;

  /// The open [buyPlusTrial] request, completed by the store events.
  Completer<bool>? _trialPurchase;
  Future<void>? _loading;

  /// Product id → when its payment was first seen pending.
  Map<String, DateTime> _pendingPayments = {};
  bool _pendingLoaded = false;

  /// The product whose purchase sheet is up (no terminal event yet).
  String? _purchasingId;
  Timer? _resumeWatchdog;

  /// Receipts being verified right now (the purchase event and the resume
  /// reconcile both see a fresh purchase within the same second).
  final Set<String> _fulfilling = {};

  /// The running [reconcile], shared by callers that arrive meanwhile.
  Future<void>? _reconciling;
  bool _reconcileAgain = false;

  /// When the account's entitlements were last merged; null = due now.
  DateTime? _entitlementsAt;

  /// Counts purchases handed out, to notice one that landed while the account's
  /// entitlements were being asked for: that answer is older than the purchase.
  int _grants = 0;
  int _grantsWhenAsked = 0;

  /// Receipts the server called refunded or invalid. The store can go on
  /// listing one (refunded without taking the product back), and it must not
  /// be granted again on every resume while the server is asked.
  final Set<String> _refused = {};
  String? _lastUserId;
  bool _disposed = false;

  String get _source => _store.platform == 'ios' ? 'app_store' : 'play';

  void _log(String event, [Map<String, Object> params = const {}]) => unawaited(_analytics.log(event, params));

  static String _analyticsName(String productId) => ProductIds.stripPrefix(productId);

  // ---- status ----

  @override
  StoreStatus get current => _status;

  @override
  Stream<StoreStatus> get status => Stream.multi((c) {
    c.add(_status);
    final sub = _statusController.stream.listen(c.add, onError: c.addError);
    c.onCancel = sub.cancel;
  });

  void _emit(StoreStatus s) {
    if (_disposed) return;
    _status = s;
    _statusController.add(s);
  }

  Set<String> get _pendingIds => Set.unmodifiable(_pendingPayments.keys);

  /// The idle status for the store as it is now; [purchased]: the product
  /// that just became owned.
  StoreStatus _idle({String? purchased, bool restored = false}) {
    final pending = _pendingIds;
    if (purchased != null) return StorePurchased(purchased, restored: restored, products: _products, pending: pending);
    if (!_connected) return StoreUnavailable(pending: pending);
    if (_products.isEmpty) return StoreProductMissing(pending: pending);
    return StoreReady(products: _products, pending: pending);
  }

  // ---- lifecycle ----

  @override
  Future<void> init() async {
    if (!_listening) {
      _listening = true;
      _purchaseSub = _store.purchases.listen(
        (p) => unawaited(_onPurchase(p)),
        onError: (Object e, StackTrace st) {
          debugPrint('iap: purchase stream error: $e');
          errors.recordNonFatal(e, st, reason: 'iap_purchase_stream');
        },
      );
      _failureSub = _store.failures.listen(
        (f) => unawaited(_onFailure(f)),
        onError: (Object e, StackTrace st) {
          debugPrint('iap: error stream error: $e');
          errors.recordNonFatal(e, st, reason: 'iap_error_stream');
        },
      );
    }
    await _loadPendingPayments();
    await _loadStore();
    if (_connected) await reconcile();
  }

  Future<void> _loadPendingPayments() async {
    if (_pendingLoaded) return;
    _pendingLoaded = true;
    try {
      final loaded = await _pending.loadPendingPayments();
      final now = _clock();
      _pendingPayments = {
        for (final e in loaded.entries)
          if (ProductIds.kindOf(e.key) != null && now.difference(e.value) < pendingPaymentExpiry) e.key: e.value,
      };
      if (_pendingPayments.length != loaded.length) await _savePendingPayments();
    } on Object catch (e, st) {
      errors.recordNonFatal(e, st, reason: 'iap_pending_payments');
    }
  }

  Future<void> _savePendingPayments() async {
    try {
      await _pending.savePendingPayments(_pendingPayments);
    } on Object catch (e, st) {
      errors.recordNonFatal(e, st, reason: 'iap_pending_payments');
    }
  }

  Future<void> _setPendingPayment(String productId, {required bool pending, DateTime? at}) async {
    if (pending == _pendingPayments.containsKey(productId)) return;
    _pendingPayments = {..._pendingPayments};
    if (pending) {
      _pendingPayments[productId] = at ?? _clock();
    } else {
      _pendingPayments.remove(productId);
    }
    await _savePendingPayments();
  }

  /// The store being unreachable (timeouts, Play Billing disconnected or
  /// unavailable, no network) is a property of the device, not a bug: it
  /// goes to the breadcrumbs instead of Crashlytics' issue list.
  static bool isStoreUnavailable(Object e) {
    if (e is TimeoutException) return true;
    final s = e.toString();
    return const [
      'service-disconnected',
      'service-unavailable',
      'billing-unavailable',
      'query-product',
      'network-error',
    ].any(s.contains);
  }

  void _recordStoreError(Object e, StackTrace st, String reason) {
    if (isStoreUnavailable(e)) {
      errors.log('$reason: store unavailable (${e.runtimeType})');
    } else {
      errors.recordNonFatal(e, st, reason: reason);
    }
  }

  /// Makes sure the store connection is up and fetches the products while any
  /// is missing (or always, with [refetch]). Coalesced.
  Future<void> _loadStore({bool refetch = false}) =>
      _loading ??= _loadStoreUnguarded(refetch).whenComplete(() => _loading = null);

  Future<void> _loadStoreUnguarded(bool refetch) async {
    final wasConnected = _connected;
    // Asked every time: the billing service can drop at any moment (the Play
    // Store updating itself), after which every plugin call fails until the
    // connection is opened again. It answers at once while it is up.
    try {
      _connected = await _store.connect().timeout(storeTimeout);
    } on Object catch (e, st) {
      debugPrint('iap: store connection failed: $e');
      _recordStoreError(e, st, 'iap_connect');
      _connected = false;
    }
    final fetch = refetch || _products.length < ProductIds.all.length;
    if (_connected == wasConnected && (!_connected || !fetch) && _status is! StoreLoading) return; // nothing new
    if (_connected && fetch) {
      try {
        final ids = _isIos ? const [...ProductIds.all, ProductIds.plusTrial] : ProductIds.all;
        final products = await _store.fetchProducts(ids).timeout(storeTimeout);
        _products = Map.unmodifiable({
          for (final p in products)
            if (ProductIds.kindOf(p.id) != null) p.id: p,
        });
        _trialProduct = products.where((p) => p.id == ProductIds.plusTrial).firstOrNull;
      } on Object catch (e, st) {
        debugPrint('iap: product fetch failed: $e');
        _recordStoreError(e, st, 'iap_fetch_price'); // what was known stays on sale
      }
      for (final id in ProductIds.all) {
        if (!_products.containsKey(id)) {
          debugPrint('iap: $id not found in the store (not created yet?)');
          errors.log('iap: product not found: ${_analyticsName(id)}');
        }
      }
    }
    if (_purchasingId == null && !_busyStatus) _emit(_idle());
  }

  bool get _busyStatus => _status is StoreVerifying || _status is StorePurchasing;

  @override
  Future<void> dispose() async {
    _disposed = true;
    _resumeWatchdog?.cancel();
    await _purchaseSub?.cancel();
    await _failureSub?.cancel();
    await _statusController.close();
    try {
      await _store.disconnect();
    } on Object {
      // nothing to do
    }
  }

  // ---- buy ----

  /// Whether [productId] is already covered: Plus by Plus; Remove ads by
  /// either product (Plus includes it).
  static bool _covered(Entitlement e, String productId) => productId == ProductIds.plus ? e.plus : e.adsRemoved;

  @override
  Future<void> buy(String productId) async {
    if (_purchasingId != null || ProductIds.kindOf(productId) == null) return;
    if (_covered(await _entitlements.read(), productId)) {
      _emit(_idle());
      return;
    }
    if (!_products.containsKey(productId)) {
      // The store may have come up (or the product been created) since.
      await _loadStore();
      if (!_products.containsKey(productId)) return;
    }
    if (_purchasingId != null) return; // a second tap while the first was getting here
    _log(AnalyticsEvents.iapStart, {'product': _analyticsName(productId)});
    _purchasingId = productId;
    _emit(StorePurchasing(productId, products: _products, pending: _pendingIds));
    await _loadStore(); // reopens a dropped connection
    if (_purchasingId != productId) return;
    if (!_connected) {
      await _onFailure(StoreFailure(StoreErrorKind.unavailable, code: 'not_connected', productId: productId));
      return;
    }
    try {
      await _store.requestPurchase(productId, accountId: _accountId());
    } on StoreFailure catch (f) {
      await _onFailure(f);
    } on Object catch (e, st) {
      debugPrint('iap: requestPurchase threw: $e');
      errors.recordNonFatal(e, st, reason: 'iap_request_purchase');
      await _onFailure(StoreFailure(StoreErrorKind.other, code: 'request_failed', productId: productId));
    }
  }

  // ---- Plus trial (iOS) ----

  bool get _isIos => _store.platform == 'ios';

  @override
  bool get plusTrialAvailable => _isIos && _trialProduct != null;

  @override
  Future<bool> buyPlusTrial() async {
    if (!_isIos) return false;
    final open = _trialPurchase;
    if (open != null) return open.future;
    await _loadStore(refetch: _trialProduct == null);
    if (_trialProduct == null || !_connected) return false;
    if (_trialPurchase case final opened?) return opened.future;
    final request = _trialPurchase = Completer<bool>();
    try {
      await _store.requestPurchase(ProductIds.plusTrial, accountId: _accountId());
    } on StoreFailure {
      _completeTrial(false);
    } on Object catch (e, st) {
      debugPrint('iap: trial requestPurchase threw: $e');
      errors.recordNonFatal(e, st, reason: 'iap_request_trial');
      _completeTrial(false);
    }
    // StoreKit answers on the purchase/failure streams; never wait forever.
    return request.future.timeout(
      const Duration(minutes: 5),
      onTimeout: () {
        _completeTrial(false);
        return false;
      },
    );
  }

  /// The free trial product arrived (also replayed at launch, or already owned
  /// after a reinstall): finish it so StoreKit stops replaying it. Grants nothing:
  /// the trial clock lives on the server (`PlusTrialController`).
  Future<void> _onTrialPurchase(StorePurchase p) async {
    if (p.state == StorePurchaseState.pending) return; // Ask to Buy: the answer comes later
    if (p.state != StorePurchaseState.purchased) {
      _completeTrial(false);
      return;
    }
    try {
      await _store.finish(p);
    } on Object catch (e, st) {
      errors.recordNonFatal(e, st, reason: 'iap_finish_trial');
    }
    _completeTrial(true);
  }

  void _completeTrial(bool delivered) {
    final request = _trialPurchase;
    _trialPurchase = null;
    if (request != null && !request.isCompleted) request.complete(delivered);
  }

  // ---- store events ----

  Future<void> _onPurchase(StorePurchase p) async {
    if (p.productId == ProductIds.plusTrial) {
      await _onTrialPurchase(p);
      return;
    }
    final kind = ProductIds.kindOf(p.productId);
    if (kind == null) return;
    final interactive = _purchasingId == p.productId || _pendingPayments.containsKey(p.productId);
    if (_purchasingId == p.productId) {
      _purchasingId = null;
      _resumeWatchdog?.cancel();
    }
    switch (p.state) {
      case StorePurchaseState.pending:
        // Not paid yet: nothing granted, nothing finished.
        if (!(await _entitlements.read()).owns(kind)) {
          if (!_pendingPayments.containsKey(p.productId)) {
            _log(AnalyticsEvents.iapPending, {'product': _analyticsName(p.productId)});
          }
          await _setPendingPayment(p.productId, pending: true, at: p.purchasedAt);
          _emit(_idle());
        }
      case StorePurchaseState.purchased:
        await _setPendingPayment(p.productId, pending: false);
        await _fulfil(p, interactive: interactive);
      case StorePurchaseState.unknown:
        debugPrint('iap: purchase in an unknown state, ignored');
        errors.log('iap: purchase in an unknown state');
        if (interactive) _emit(_idle());
    }
  }

  Future<void> _onFailure(StoreFailure f) async {
    // The trial sheet was cancelled or failed (a failure without a product id
    // belongs to the trial only while no paid purchase is open).
    if (f.productId == ProductIds.plusTrial ||
        (f.productId == null && _trialPurchase != null && _purchasingId == null)) {
      _completeTrial(false);
      return;
    }
    final productId = f.productId ?? _purchasingId;
    if (productId != null && ProductIds.kindOf(productId) == null) return;
    // On iOS a refusal both throws from requestPurchase and arrives on the
    // error stream; only the first one finds the purchase still open.
    final open = _purchasingId != null && (f.productId == null || f.productId == _purchasingId);
    if (!open && f.kind != StoreErrorKind.alreadyOwned) return;
    _purchasingId = null;
    _resumeWatchdog?.cancel();
    final product = <String, Object>{'product': ?(productId == null ? null : _analyticsName(productId))};
    switch (f.kind) {
      case StoreErrorKind.cancelled:
        _log(AnalyticsEvents.iapCancel, product);
        _emit(_idle());
      case StoreErrorKind.pending:
        _log(AnalyticsEvents.iapPending, product);
        if (productId != null) await _setPendingPayment(productId, pending: true);
        _emit(_idle());
      case StoreErrorKind.alreadyOwned:
        // The store says they own it and we don't know: pick it up.
        await _restoreOwned(interactive: true);
        final owned = productId == null
            ? (await _entitlements.read()).adsRemoved
            : _covered(await _entitlements.read(), productId);
        if (!owned) {
          _log(AnalyticsEvents.iapError, {'code': 'already_owned', ...product});
          _emit(StoreError('already_owned', productId: productId, products: _products, pending: _pendingIds));
        }
      case StoreErrorKind.unavailable:
      case StoreErrorKind.other:
        _log(AnalyticsEvents.iapError, {'code': f.code, ...product});
        _emit(StoreError(f.code, productId: productId, products: _products, pending: _pendingIds));
    }
  }

  // ---- verify → grant → finish ----

  /// [recheck]: ask the server about it even though it is marked verified.
  Future<void> _fulfil(
    StorePurchase p, {
    required bool interactive,
    bool restoring = false,
    bool recheck = false,
  }) async {
    if (!_fulfilling.add(p.identity)) return;
    try {
      await _fulfilUnguarded(p, interactive: interactive, restoring: restoring, recheck: recheck);
    } on Object catch (e, st) {
      debugPrint('iap: fulfil failed: $e');
      errors.recordNonFatal(e, st, reason: 'iap_fulfil');
      if (interactive) _emit(_idle());
    } finally {
      _fulfilling.remove(p.identity);
    }
  }

  Future<void> _fulfilUnguarded(
    StorePurchase p, {
    required bool interactive,
    required bool restoring,
    required bool recheck,
  }) async {
    final kind = ProductIds.kindOf(p.productId)!;
    final queue = await _pending.load();
    final queued = queue.where((e) => e.key == p.identity).firstOrNull;
    final current = await _entitlements.read();

    // Already verified and nothing outstanding: at most finish it.
    if (current.owns(kind) && current.isVerifiedFor(kind) && queued == null && !recheck) {
      await _finish(p);
      if (interactive || restoring) _emit(_idle(purchased: p.productId, restored: !interactive));
      return;
    }

    // Refused before: only the server can bring it back (a reversed refund).
    if (_refused.contains(p.identity)) {
      if (await _verify(_receiptFor(p)) != VerifyOutcome.verified) return;
      _refused.remove(p.identity);
    }

    // The store says paid: the player gets it now, verified or not.
    _grants++;
    await _entitlements.grant(kind, source: restoring ? 'restore' : _source);
    if (interactive) _emit(StoreVerifying(p.productId, products: _products, pending: _pendingIds));

    final receipt = _receiptFor(p);
    final outcome = await _verify(receipt);
    switch (outcome) {
      case VerifyOutcome.verified:
        await _entitlements.markVerified(kind, at: _clock());
        await _dequeue(p.identity);
        await _finish(p);
        if (interactive) _logSuccess(p.productId, verified: true);
        _emit(_idle(purchased: p.productId, restored: !interactive));
      case VerifyOutcome.later:
        final entry =
            queued?.copyWith(attempts: queued.attempts + 1) ??
            PendingVerification(receipt: receipt, purchasedAt: p.purchasedAt ?? _clock(), attempts: 1);
        final acked = await _maybeForceAcknowledge(p, entry);
        await _enqueue(acked);
        if (interactive) _logSuccess(p.productId, verified: false);
        _emit(_idle(purchased: p.productId, restored: !interactive));
      case VerifyOutcome.boundElsewhere:
        await _finish(p);
        await _dequeue(p.identity);
        if (interactive) _logSuccess(p.productId, verified: false);
        _emit(_idle(purchased: p.productId, restored: !interactive));
      case VerifyOutcome.refunded:
      case VerifyOutcome.invalid:
        _refused.add(p.identity);
        final latest = await _entitlements.read();
        if (outcome == VerifyOutcome.refunded || recheck || !latest.isVerifiedFor(kind)) {
          await _entitlements.revoke(kind, source: 'server');
        }
        await _dequeue(p.identity);
        // iOS: finish so StoreKit stops replaying it. Android: leave it
        // unacknowledged so Play refunds it.
        if (_store.platform == 'ios') await _finish(p);
        final code = outcome == VerifyOutcome.refunded ? 'refunded' : 'invalid';
        if (interactive) {
          _log(AnalyticsEvents.iapError, {'code': code, 'product': _analyticsName(p.productId)});
          _emit(StoreError(code, productId: p.productId, products: _products, pending: _pendingIds));
        } else {
          _emit(_idle());
        }
    }
  }

  /// `iap_success`: `product`, `verified`, and the price as GA4's `value` +
  /// `currency` when the store told us (docs/ANALYTICS.md, "Purchases").
  void _logSuccess(String productId, {required bool verified}) {
    final product = _products[productId];
    _log(AnalyticsEvents.iapSuccess, {
      'product': _analyticsName(productId),
      'verified': verified ? 1 : 0,
      if (product?.value != null && product?.currency != null) ...{
        'value': product!.value!,
        'currency': product.currency!,
      },
    });
  }

  /// Acknowledges an Android purchase we still couldn't verify once it is
  /// [acknowledgeDeadline] old. iOS has no auto-refund, so its transaction
  /// stays unfinished (StoreKit replays it, which is the retry).
  Future<PendingVerification> _maybeForceAcknowledge(StorePurchase p, PendingVerification entry) async {
    if (_store.platform != 'android' || p.acknowledged || entry.acknowledged) {
      return p.acknowledged ? entry.copyWith(acknowledged: true) : entry;
    }
    if (_clock().difference(entry.purchasedAt) < acknowledgeDeadline) return entry;
    debugPrint('iap: acknowledging an unverified purchase before Play refunds it');
    errors.log('iap: force-acknowledging an unverified purchase');
    final ok = await _finish(p);
    return ok ? entry.copyWith(acknowledged: true) : entry;
  }

  /// True when finished (or nothing to do).
  Future<bool> _finish(StorePurchase p) async {
    if (p.platform == 'android' && p.acknowledged) return true;
    try {
      await _store.finish(p);
      return true;
    } on Object catch (e, st) {
      // Not fatal: it comes back on the next reconcile.
      debugPrint('iap: finish failed: $e');
      errors.recordNonFatal(e, st, reason: 'iap_finish');
      return false;
    }
  }

  /// The receipt for the backend, with the price the store showed for the
  /// product (Play's purchase record has none; the backend's revenue
  /// figures need it). Apple's own signed price wins on the server.
  PurchaseReceipt _receiptFor(StorePurchase p) {
    final product = _products[p.productId];
    return p.platform == 'ios'
        ? PurchaseReceipt(
            platform: 'ios',
            productId: p.productId,
            transactionId: p.transactionId,
            signedTransaction: p.signedTransaction,
            priceMicros: product?.priceMicros,
            currency: product?.currency,
          )
        : PurchaseReceipt(
            platform: 'android',
            productId: p.productId,
            purchaseToken: p.purchaseToken,
            priceMicros: product?.priceMicros,
            currency: product?.currency,
          );
  }

  @visibleForTesting
  static VerifyOutcome classify(ApiResult<VerifyResponse> r) {
    if (r.isSuccess) {
      final v = r.value!;
      return switch (v.state) {
        ReceiptState.verified => v.valid ? VerifyOutcome.verified : VerifyOutcome.invalid,
        ReceiptState.pending => VerifyOutcome.later,
        ReceiptState.refunded => VerifyOutcome.refunded,
        ReceiptState.invalid => VerifyOutcome.invalid,
      };
    }
    if (r.statusCode == 409) return VerifyOutcome.boundElsewhere;
    // Only the server's own `invalid` or `refunded` takes a paid product away.
    // Any failed answer (a proxy's 403, a 404, a 422 from a version mismatch)
    // says nothing about the purchase.
    return VerifyOutcome.later;
  }

  Future<VerifyOutcome> _verify(PurchaseReceipt receipt) async {
    if (!_hasSession()) return VerifyOutcome.later; // a 401 would only churn the session
    try {
      return classify(await _api.verify(receipt));
    } on Object catch (e, st) {
      debugPrint('iap: verify threw: $e');
      errors.recordNonFatal(e, st, reason: 'iap_verify');
      return VerifyOutcome.later;
    }
  }

  Future<void> _enqueue(PendingVerification entry) async {
    final queue = await _pending.load();
    await _pending.save([
      for (final e in queue)
        if (e.key != entry.key) e,
      entry,
    ]);
  }

  Future<void> _dequeue(String key) async {
    final queue = await _pending.load();
    if (queue.any((e) => e.key == key)) {
      await _pending.save([
        for (final e in queue)
          if (e.key != key) e,
      ]);
    }
  }

  /// Retries queued receipts the store didn't re-report (iOS finished, store
  /// offline). [skip]: keys already handled by this pass.
  Future<void> _retryPending({Set<String> skip = const {}}) async {
    for (final entry in await _pending.load()) {
      if (skip.contains(entry.key)) continue;
      final kind = ProductIds.kindOf(entry.receipt.productId);
      if (kind == null) {
        await _dequeue(entry.key);
        continue;
      }
      final outcome = await _verify(entry.receipt);
      switch (outcome) {
        case VerifyOutcome.verified:
          await _entitlements.markVerified(kind, at: _clock());
          await _dequeue(entry.key);
        case VerifyOutcome.later:
          await _enqueue(entry.copyWith(attempts: entry.attempts + 1));
        case VerifyOutcome.boundElsewhere:
          await _dequeue(entry.key);
        case VerifyOutcome.refunded:
        case VerifyOutcome.invalid:
          _refused.add(entry.key);
          final latest = await _entitlements.read();
          if (outcome == VerifyOutcome.refunded || !latest.isVerifiedFor(kind)) {
            await _entitlements.revoke(kind, source: 'server');
          }
          await _dequeue(entry.key);
      }
    }
  }

  // ---- restore / reconcile ----

  /// The account's entitlements when they are due ([entitlementRefresh]) and
  /// can be asked for, else null. A failure changes nothing and stays due.
  Future<ServerEntitlements?> _dueEntitlements() async {
    final user = _lastUserId;
    if (user == null || !_hasSession() || _purchasingId != null) return null;
    final last = _entitlementsAt;
    if (last != null && _clock().difference(last).abs() < entitlementRefresh) return null;
    final account = _accountId();
    _grantsWhenAsked = _grants;
    try {
      final r = await _api.entitlements();
      // Another account signed in meanwhile: its own run asks for it.
      if (!r.isSuccess || user != _lastUserId || account != _accountId()) return null;
      return r.value;
    } on Object catch (e, st) {
      debugPrint('iap: entitlements threw: $e');
      errors.recordNonFatal(e, st, reason: 'iap_entitlements');
      return null;
    }
  }

  /// Applies the account's entitlements. A product the account has is granted;
  /// a server-verified one it no longer has was refunded, or belongs to another
  /// account of this player. Which one is only known per receipt, so a product
  /// in [owned] (what this phone's store lists) is not touched here but
  /// returned, to be verified again. [owned] null = the store could not be
  /// read: nothing is taken away, and the next reconcile asks again.
  Future<Set<EntitlementKind>> _mergeEntitlements(ServerEntitlements server, List<StorePurchase>? owned) async {
    final now = _clock();
    final recheck = <EntitlementKind>{};
    // A purchase is under way or just landed: the answer may be out of date.
    if (_purchasingId != null || _fulfilling.isNotEmpty || _grants != _grantsWhenAsked) return recheck;
    if (server.any) {
      // Grants only. (`remove_ads` next to `plus` is implied by it.)
      await _entitlements.markVerified(server.plus ? EntitlementKind.plus : EntitlementKind.removeAds, at: now);
    }
    if (server.plus && server.removeAds) {
      _entitlementsAt = now;
      return recheck;
    }
    var unknown = false;
    for (final kind in EntitlementKind.values) {
      if (kind == EntitlementKind.plus ? server.plus : server.removeAds) continue;
      if (!(await _entitlements.read()).isVerifiedFor(kind)) continue;
      if (owned == null) {
        unknown = true;
      } else if (owned.any((p) => p.state == StorePurchaseState.purchased && ProductIds.kindOf(p.productId) == kind)) {
        recheck.add(kind);
      } else {
        await _entitlements.revoke(kind, source: 'server');
        if (_status is StorePurchased) _emit(_idle());
      }
    }
    if (!unknown) _entitlementsAt = now;
    return recheck;
  }

  /// Runs every owned purchase of ours through [_fulfil] and refreshes the
  /// pending payments from what the store reports. Returns the keys seen.
  /// [server]: the account's entitlements, merged once the store was read.
  Future<Set<String>> _restoreOwned({required bool interactive, ServerEntitlements? server}) async {
    final seen = <String>{};
    final List<StorePurchase> owned;
    try {
      if (!_connected) {
        if (server != null) await _mergeEntitlements(server, null);
        return seen;
      }
      owned = await _store.ownedPurchases().timeout(storeTimeout);
    } on Object {
      if (server != null) await _mergeEntitlements(server, null);
      rethrow;
    }
    final recheck = server == null ? const <EntitlementKind>{} : await _mergeEntitlements(server, owned);
    await _syncPendingPayments(owned);
    for (final p in owned) {
      final kind = ProductIds.kindOf(p.productId);
      if (kind == null || p.state != StorePurchaseState.purchased) continue;
      seen.add(p.identity);
      await _fulfil(p, interactive: false, restoring: interactive, recheck: recheck.contains(kind));
    }
    return seen;
  }

  /// A remembered pending payment is dropped once its product is owned,
  /// when it is older than [pendingPaymentExpiry], and on Android as soon as
  /// Play stops listing it (Play lists pending purchases; StoreKit doesn't
  /// list Ask to Buy requests, so iOS keeps it until it expires).
  Future<void> _syncPendingPayments(List<StorePurchase> owned) async {
    final now = _clock();
    final storePending = {
      for (final p in owned)
        if (p.state == StorePurchaseState.pending && ProductIds.kindOf(p.productId) != null)
          p.productId: p.purchasedAt ?? now,
    };
    final purchased = {
      for (final p in owned)
        if (p.state == StorePurchaseState.purchased) p.productId,
    };
    final android = _store.platform == 'android';
    final next = <String, DateTime>{
      for (final e in _pendingPayments.entries)
        if (!purchased.contains(e.key) &&
            now.difference(e.value) < pendingPaymentExpiry &&
            (!android || storePending.containsKey(e.key)))
          e.key: e.value,
    };
    for (final e in storePending.entries) {
      if (!purchased.contains(e.key)) next.putIfAbsent(e.key, () => e.value);
    }
    if (next.length == _pendingPayments.length && next.keys.every(_pendingPayments.containsKey)) return;
    _pendingPayments = next;
    await _savePendingPayments();
    if (_purchasingId == null && !_busyStatus) _emit(_idle());
  }

  @override
  Future<RestoreOutcome> restore() async {
    if (_purchasingId != null) return RestoreOutcome.failed;
    await _loadStore();
    if (!_connected) {
      final owned = (await _entitlements.read()).adsRemoved;
      _log(AnalyticsEvents.iapRestore, {'result': owned ? 'restored' : 'unavailable'});
      return owned ? RestoreOutcome.restored : RestoreOutcome.unavailable;
    }
    try {
      await _store.syncWithStore().timeout(const Duration(seconds: 60));
    } on Object catch (e, st) {
      // A failed sync still leaves the store's local view to read.
      debugPrint('iap: store sync failed: $e');
      errors.recordNonFatal(e, st, reason: 'iap_store_sync');
    }
    try {
      final seen = await _restoreOwned(interactive: true);
      // Nothing on this store account: the backend may know the account
      // bought it elsewhere (e.g. on the other platform).
      if (seen.isEmpty && _hasSession()) {
        final r = await _api.restore(_store.platform, const []);
        if (r.isSuccess && r.value!.any) {
          await _entitlements.mergeServer(removeAds: r.value!.removeAds, plus: r.value!.plus, at: _clock());
        }
      }
      final e = await _entitlements.read();
      final owned = e.adsRemoved;
      _log(AnalyticsEvents.iapRestore, {'result': owned ? 'restored' : 'nothing'});
      _emit(_idle(purchased: owned ? (e.plus ? ProductIds.plus : ProductIds.removeAds) : null, restored: true));
      return owned ? RestoreOutcome.restored : RestoreOutcome.nothingToRestore;
    } on Object catch (e, st) {
      debugPrint('iap: restore failed: $e');
      errors.recordNonFatal(e, st, reason: 'iap_restore');
      _log(AnalyticsEvents.iapRestore, {'result': 'failed'});
      _log(AnalyticsEvents.iapError, {'code': 'restore_failed'});
      _emit(_idle());
      return RestoreOutcome.failed;
    }
  }

  @override
  Future<void> reconcile() => _reconcile();

  /// One run at a time. [again]: what changed must be seen by a full run, so
  /// a run already under way is followed by another (and waited for).
  Future<void> _reconcile({bool again = false}) async {
    if (_disposed) return;
    if (_purchasingId != null) {
      // Backing out of the sheet sometimes emits nothing. Give a real event
      // a moment to land, then drop the spinner.
      _resumeWatchdog?.cancel();
      _resumeWatchdog = Timer(resumeCancelGrace, () {
        if (_purchasingId == null) return;
        _purchasingId = null;
        _emit(_idle());
      });
    }
    final running = _reconciling;
    if (running != null) {
      if (!again) return;
      _reconcileAgain = true;
      return running;
    }
    await (_reconciling = _runReconcile());
  }

  Future<void> _runReconcile() async {
    try {
      do {
        _reconcileAgain = false;
        await _reconcileOnce();
      } while (_reconcileAgain && !_disposed);
    } finally {
      _reconciling = null; // in the same step as the last check, so no request is lost
    }
  }

  Future<void> _reconcileOnce() async {
    await _loadPendingPayments();
    await _loadStore();
    final server = await _dueEntitlements();
    var seen = <String>{};
    try {
      seen = await _restoreOwned(interactive: false, server: server);
    } on Object catch (e, st) {
      debugPrint('iap: reading owned purchases failed: $e');
      _recordStoreError(e, st, 'iap_read_owned');
    }
    await _retryPending(skip: seen);
    // A "Verifying…" left over from a purchase that died mid-flight.
    if (_status is StoreVerifying && _fulfilling.isEmpty) _emit(_idle());
  }

  @override
  Future<void> onSessionChanged(String? backendUserId) async {
    if (backendUserId == null || _disposed) return;
    if (backendUserId != _lastUserId) {
      _lastUserId = backendUserId;
      _entitlementsAt = null; // another account: its entitlements are due now
      _refused.clear();
    }
    // A run that started under the previous account must not be the last word.
    await _reconcile(again: true);
  }
}
