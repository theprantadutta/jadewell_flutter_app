import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../platform/iap/purchase_service.dart';
import '../../../state/entitlement_providers.dart';

export '../../../platform/iap/purchase_service.dart' show ProductIds, RestoreOutcome, StoreProduct;

/// What the Store screen shows.
enum StoreView {
  /// Connecting to the store / fetching the prices.
  loading,

  /// No billing here, or neither product exists in the store yet, and the
  /// player owns nothing.
  notAvailable,

  /// The choice: one card per product the player can still buy.
  choose,

  /// Everything there is to own is owned (Plus; or Remove ads while Plus
  /// isn't on sale): a thank-you.
  thanks,
}

/// One selectable card.
class StoreOffer {
  const StoreOffer({required this.product, this.pending = false, this.upgrade = false});

  final StoreProduct product;

  /// Its payment is waiting to clear: no Buy for it until it does.
  final bool pending;

  /// Plus for a player who already owns Remove ads.
  final bool upgrade;

  String get id => product.id;
  bool get isPlus => id == ProductIds.plus;

  @override
  bool operator ==(Object other) =>
      other is StoreOffer && other.product == product && other.pending == pending && other.upgrade == upgrade;

  @override
  int get hashCode => Object.hash(product, pending, upgrade);
}

class StoreState {
  const StoreState({
    required this.view,
    this.offers = const [],
    this.ownsRemoveAds = false,
    this.ownsPlus = false,
    this.purchasingId,
    this.verifyingId,
    this.errorProductId,
    this.errorCode,
    this.purchasedId,
    this.restoredOnly = true,
  });

  final StoreView view;

  /// Plus first (the recommended option), then Remove ads; only what the
  /// store sells and the player doesn't own (plus a product in flight).
  final List<StoreOffer> offers;
  final bool ownsRemoveAds;
  final bool ownsPlus;

  /// The store sheet is up for this product.
  final String? purchasingId;

  /// The backend is checking this product's receipt.
  final String? verifyingId;

  /// The last purchase of this product failed ([errorCode]).
  final String? errorProductId;
  final String? errorCode;

  /// The product the latest status reports as owned.
  final String? purchasedId;

  /// [purchasedId] came from Restore / a resume, not a purchase just now
  /// (no celebration).
  final bool restoredOnly;

  bool get adsRemoved => ownsRemoveAds || ownsPlus;
  bool get busy => view == StoreView.loading || purchasingId != null || verifyingId != null;

  /// `iap_view` `state`.
  String get analyticsState => switch (view) {
        StoreView.loading => 'loading',
        StoreView.notAvailable => 'unavailable',
        StoreView.choose => 'ready',
        StoreView.thanks => 'owned',
      };

  StoreOffer? offer(String id) => offers.where((o) => o.id == id).firstOrNull;
}

final storeControllerProvider = NotifierProvider.autoDispose<StoreController, StoreState>(StoreController.new);

/// The Store screen's view model: store status + local entitlements.
class StoreController extends Notifier<StoreState> {
  @override
  StoreState build() {
    final owned = ref.watch(entitlementProvider);
    final status = ref.watch(storeStatusProvider).value ?? const StoreLoading();
    return derive(status, owned: owned);
  }

  /// Pure mapping (unit-tested). An in-flight purchase keeps its card on
  /// screen even though the product is granted the moment the store says
  /// paid; otherwise the entitlement decides what is still for sale.
  static StoreState derive(StoreStatus status, {required Entitlement owned}) {
    final purchasing = status is StorePurchasing ? status.productId : null;
    final verifying = status is StoreVerifying ? status.productId : null;
    final inFlight = purchasing ?? verifying;
    final error = status is StoreError ? status : null;
    final purchased = status is StorePurchased ? status : null;

    bool forSale(String id) {
      if (id == inFlight) return true;
      return id == ProductIds.plus ? !owned.plus : !owned.adsRemoved;
    }

    final offers = [
      for (final id in const [ProductIds.plus, ProductIds.removeAds])
        if (status.products[id] case final p? when forSale(id))
          StoreOffer(
            product: p,
            pending: status.pending.contains(id),
            upgrade: id == ProductIds.plus && owned.removeAds,
          ),
    ];

    final StoreView view;
    if (inFlight != null) {
      view = StoreView.choose;
    } else if (owned.plus) {
      view = StoreView.thanks;
    } else if (status is StoreLoading) {
      view = StoreView.loading;
    } else if (offers.isEmpty) {
      view = owned.adsRemoved ? StoreView.thanks : StoreView.notAvailable;
    } else {
      view = StoreView.choose;
    }

    return StoreState(
      view: view,
      offers: view == StoreView.choose ? offers : const [],
      ownsRemoveAds: owned.removeAds,
      ownsPlus: owned.plus,
      purchasingId: purchasing,
      verifyingId: verifying,
      errorProductId: error?.productId,
      errorCode: error?.code,
      purchasedId: purchased?.productId,
      restoredOnly: purchased?.restored ?? true,
    );
  }

  Future<void> buy(String productId) => ref.read(purchaseServiceProvider).buy(productId);

  Future<RestoreOutcome> restore() => ref.read(purchaseServiceProvider).restore();
}
