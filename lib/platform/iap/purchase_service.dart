import 'dart:async';

import '../../data/repositories/entitlement_repository.dart' show EntitlementKind;

export '../../data/repositories/entitlement_repository.dart' show EntitlementKind;

/// Store product ids (both stores use the same ids). Both are non-consumable
/// one-time purchases (docs/IAP.md).
abstract final class ProductIds {
  static const prefix = 'com.pranta.jadewell.';
  static const removeAds = '${prefix}remove_ads';
  static const plus = '${prefix}plus';

  /// iOS only: the free "Jadewell Plus 3-day Trial" non-consumable the app buys to
  /// start the trial (App Store guideline 3.1.1; docs/IAP.md, "Plus trial"). Not in
  /// [all] and not an [EntitlementKind]: it grants nothing, is never verified, and
  /// [kindOf] returns null for it, so the purchase flows skip it.
  static const plusTrial = '${prefix}plus_trial';

  static const all = [removeAds, plus];

  /// `com.pranta.jadewell.remove_ads` → `remove_ads` (analytics, logs).
  static String stripPrefix(String id) => id.startsWith(prefix) ? id.substring(prefix.length) : id;

  static String withPrefix(String id) => id.startsWith(prefix) ? id : '$prefix$id';

  /// The entitlement a product grants, or null for an id we don't sell.
  static EntitlementKind? kindOf(String id) => switch (id) {
        removeAds => EntitlementKind.removeAds,
        plus => EntitlementKind.plus,
        _ => null,
      };

  static String idOf(EntitlementKind kind) => switch (kind) {
        EntitlementKind.removeAds => removeAds,
        EntitlementKind.plus => plus,
      };
}

/// A product the store offers right now, with its localized price.
class StoreProduct {
  const StoreProduct({required this.id, required this.price, this.priceMicros, this.currency});

  final String id;

  /// The store's own localized price string ("\$2.99", "2,99 €"). Shown as is.
  final String price;

  /// The same price in micros of [currency] (analytics revenue, the
  /// backend's price fields). Null when the store didn't say.
  final int? priceMicros;

  /// ISO 4217 code, upper case.
  final String? currency;

  /// [priceMicros] as a decimal amount (GA4 `value`).
  double? get value => priceMicros == null ? null : priceMicros! / 1000000;

  @override
  bool operator ==(Object other) =>
      other is StoreProduct &&
      other.id == id &&
      other.price == price &&
      other.priceMicros == priceMicros &&
      other.currency == currency;

  @override
  int get hashCode => Object.hash(id, price, priceMicros, currency);
}

/// What the Store screen shows. Emitted by [PurchaseService.status]. Every
/// status carries the [products] the store sells right now and the products
/// with a [pending] payment, so the screen can show both cards whatever is
/// happening to one of them.
sealed class StoreStatus {
  const StoreStatus({this.products = const {}, this.pending = const {}});

  /// Sellable products by id (only those the store returned with a price).
  final Map<String, StoreProduct> products;

  /// Product ids whose payment has not cleared yet (cash, carrier billing,
  /// parental approval). Nothing is granted for them until it does.
  final Set<String> pending;

  /// The localized price of [productId], or null when the store doesn't sell it.
  String? priceOf(String productId) => products[productId]?.price;

  /// The product this status is about (purchasing / verifying / purchased /
  /// error); null for the idle statuses.
  String? get productId => null;
}

/// Billing is not available here (no Play Store, sideloaded build, simulator
/// without StoreKit config, or the connection failed). "Not available yet".
class StoreUnavailable extends StoreStatus {
  const StoreUnavailable({super.pending});
}

/// The store answered but knows neither product (not created in the
/// console yet). Shown exactly like [StoreUnavailable].
class StoreProductMissing extends StoreStatus {
  const StoreProductMissing({super.pending});
}

/// Connecting / fetching the products.
class StoreLoading extends StoreStatus {
  const StoreLoading();
}

/// Ready to buy whatever is in [products].
class StoreReady extends StoreStatus {
  const StoreReady({required super.products, super.pending});
}

/// The store's purchase sheet is up for [productId].
class StorePurchasing extends StoreStatus {
  const StorePurchasing(this.productId, {super.products, super.pending});
  @override
  final String productId;
}

/// The store confirmed payment for [productId]; our backend is checking the receipt.
class StoreVerifying extends StoreStatus {
  const StoreVerifying(this.productId, {super.products, super.pending});
  @override
  final String productId;
}

/// [productId] is owned. [restored] when it came from Restore / a resume
/// rather than a purchase made just now (no celebration then).
class StorePurchased extends StoreStatus {
  const StorePurchased(this.productId, {this.restored = false, super.products, super.pending});
  @override
  final String? productId;
  final bool restored;
}

/// A purchase or restore failed. [code] is a short machine code (analytics).
class StoreError extends StoreStatus {
  const StoreError(this.code, {this.productId, super.products, super.pending});
  final String code;
  @override
  final String? productId;
}

/// What a restore found.
enum RestoreOutcome { restored, nothingToRestore, unavailable, failed }

/// In-app purchases (Remove ads, Jadewell Plus). Implementations:
/// [UnavailablePurchaseService] (default, tests) and `PurchaseServiceImpl`
/// (flutter_inapp_purchase).
abstract interface class PurchaseService {
  /// Connects to the store and fetches the products. Never throws; never
  /// blocks start-up (call it unawaited).
  Future<void> init();

  /// The latest status; replays the current one to new listeners.
  Stream<StoreStatus> get status;
  StoreStatus get current;

  /// Opens the store sheet for [productId] (one of [ProductIds.all]). The
  /// outcome arrives on [status].
  Future<void> buy(String productId);

  /// Restore purchases (iOS requires a visible button; Android too).
  Future<RestoreOutcome> restore();

  /// App resumed: re-read the store's owned purchases, finish anything left
  /// unfinished, retry pending verifications, clear a stuck "Verifying…".
  Future<void> reconcile();

  /// The backend session changed user (or came online): fetch the account's
  /// entitlements and merge them, then retry pending verifications.
  Future<void> onSessionChanged(String? backendUserId);

  /// iOS: whether the store has the free trial product ([ProductIds.plusTrial]).
  /// Always false elsewhere (Android starts the trial without a purchase).
  bool get plusTrialAvailable;

  /// iOS: "buys" the free trial product and finishes the transaction. True once
  /// the store delivered it (also when it was already owned), false when the
  /// player cancelled or the store failed. Never touches entitlements.
  Future<bool> buyPlusTrial();

  Future<void> dispose();
}

/// No store at all: the Store screen shows "Not available yet".
class UnavailablePurchaseService implements PurchaseService {
  const UnavailablePurchaseService();

  @override
  Future<void> init() async {}

  @override
  Stream<StoreStatus> get status => Stream.value(const StoreUnavailable());

  @override
  StoreStatus get current => const StoreUnavailable();

  @override
  Future<void> buy(String productId) async {}

  @override
  Future<RestoreOutcome> restore() async => RestoreOutcome.unavailable;

  @override
  Future<void> reconcile() async {}

  @override
  Future<void> onSessionChanged(String? backendUserId) async {}

  @override
  bool get plusTrialAvailable => false;

  @override
  Future<bool> buyPlusTrial() async => false;

  @override
  Future<void> dispose() async {}
}

// ---------------------------------------------------------------------------
// Store adapter: the seam between the purchase logic and the billing plugin,
// so the whole flow is testable with a fake store.
// ---------------------------------------------------------------------------

enum StorePurchaseState { pending, purchased, unknown }

/// A purchase as the store reported it, plugin-neutral.
class StorePurchase {
  const StorePurchase({
    required this.productId,
    required this.state,
    required this.platform,
    this.purchaseToken,
    this.transactionId,
    this.signedTransaction,
    this.acknowledged = false,
    this.purchasedAt,
    this.native,
  });

  final String productId;
  final StorePurchaseState state;

  /// `android` or `ios`.
  final String platform;

  /// Android purchase token.
  final String? purchaseToken;

  /// iOS transaction id (Android: the order id, informational only).
  final String? transactionId;

  /// iOS signed transaction (JWS).
  final String? signedTransaction;

  /// Android: already acknowledged with Play.
  final bool acknowledged;

  /// When the store says it was bought (Play's 3-day acknowledge window
  /// starts here).
  final DateTime? purchasedAt;

  /// The plugin's own object, handed back to [StoreAdapter.finish].
  final Object? native;

  /// De-duplication key across replays.
  String get identity => purchaseToken ?? transactionId ?? signedTransaction ?? productId;
}

enum StoreErrorKind { cancelled, alreadyOwned, pending, unavailable, other }

class StoreFailure {
  const StoreFailure(this.kind, {this.code = 'unknown', this.productId});
  final StoreErrorKind kind;

  /// The store's error code name (analytics only; never shown).
  final String code;
  final String? productId;
}

abstract interface class StoreAdapter {
  /// `android` or `ios`.
  String get platform;

  /// Purchase updates (new purchases, cleared pending payments, replays).
  Stream<StorePurchase> get purchases;
  Stream<StoreFailure> get failures;

  /// True when billing is available.
  Future<bool> connect();

  /// The products of [productIds] the store sells, with their localized
  /// prices. A product the store doesn't know is left out.
  Future<List<StoreProduct>> fetchProducts(List<String> productIds);

  /// Launches the store sheet. Throws [StoreFailure] on a synchronous refusal.
  Future<void> requestPurchase(String productId, {String? accountId});

  /// Acknowledge (Android) / finish (iOS). Throws on failure.
  Future<void> finish(StorePurchase purchase);

  /// Everything the store says this account owns (incl. unfinished).
  Future<List<StorePurchase>> ownedPurchases();

  /// Asks the store to sync with its servers (iOS may prompt for sign-in).
  Future<void> syncWithStore();

  Future<void> disconnect();
}
