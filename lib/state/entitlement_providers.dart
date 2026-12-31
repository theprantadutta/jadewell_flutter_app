import 'dart:async';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/api/purchases_api.dart';
import '../data/repositories/entitlement_repository.dart';
import '../platform/iap/purchase_service.dart';
import 'app_providers.dart';
import 'data_providers.dart';
import 'platform_providers.dart';
import 'plus_trial.dart';
import 'session_controller.dart';

export '../data/repositories/entitlement_repository.dart' show Entitlement, EntitlementKind;

// ---- wiring (main.dart overrides the defaults) ----

/// In-memory by default (tests); main.dart points it at
/// [driftEntitlementRepositoryProvider].
final entitlementRepositoryProvider = Provider<EntitlementRepository>((ref) => MemoryEntitlementRepository());

final driftEntitlementRepositoryProvider = Provider<EntitlementRepository>(
  (ref) => DriftEntitlementRepository(ref.watch(databaseProvider)),
);

final purchasesApiProvider = Provider<PurchasesApi>((ref) => PurchasesApi(ref.watch(apiClientProvider)));

/// No store by default ("Not available yet"); main.dart overrides it with
/// `PurchaseServiceImpl`.
final purchaseServiceProvider = Provider<PurchaseService>((ref) => const UnavailablePurchaseService());

// ---- read models ----

/// What the player owns, synchronously (`Entitlement.none` until the local
/// row has loaded, a few ms after start). The ad service follows
/// `adsRemoved` and `plus` through [startPurchases]; anything else can
/// `ref.watch` it.
final entitlementProvider = NotifierProvider<EntitlementController, Entitlement>(EntitlementController.new);

class EntitlementController extends Notifier<Entitlement> {
  @override
  Entitlement build() {
    final sub = ref.watch(entitlementRepositoryProvider).watch().listen((e) => state = e);
    ref.onDispose(sub.cancel);
    return Entitlement.none;
  }
}

/// The Store's status (price, purchasing, verifying, …).
final storeStatusProvider = StreamProvider<StoreStatus>((ref) => ref.watch(purchaseServiceProvider).status);

/// The cheapest product the player could still buy, by its store price
/// (Settings shows it next to "Remove ads & Plus"). Null while the store
/// sells nothing the player doesn't already own. With Remove ads owned that
/// is Plus (the upgrade).
final lowestOfferPriceProvider = Provider<String?>((ref) {
  final products = _currentStatus(ref).products;
  final owned = ref.watch(entitlementProvider);
  final offers = [
    for (final p in products.values)
      if (p.id == ProductIds.plus ? !owned.plus : !owned.adsRemoved) p,
  ];
  if (offers.isEmpty) return null;
  // Remove ads is the cheaper product by design; compare micros when known.
  offers.sort((a, b) {
    final am = a.priceMicros, bm = b.priceMicros;
    if (am != null && bm != null && a.currency == b.currency) return am.compareTo(bm);
    return a.id == ProductIds.removeAds ? -1 : (b.id == ProductIds.removeAds ? 1 : 0);
  });
  return offers.first.price;
});

/// The localized Plus price, or null while the store doesn't sell it (the
/// "Get Plus" links hide then).
final plusPriceProvider = Provider<String?>((ref) => _currentStatus(ref).priceOf(ProductIds.plus));

/// The store status now, also before [storeStatusProvider]'s first event
/// (a one-off `ref.read` from a sheet would otherwise see nothing).
StoreStatus _currentStatus(Ref ref) =>
    ref.watch(storeStatusProvider).value ?? ref.watch(purchaseServiceProvider).current;

// ---- start-up ----

/// Device checks of the Plus paths without a purchase:
/// `flutter build apk --profile --dart-define=JW_PLUS=true`. Never in release.
const kForcePlus = !kReleaseMode && bool.fromEnvironment('JW_PLUS');

/// Call once from main.dart after the container exists. Never blocks:
///
/// * connects to the store and reconciles owned purchases (background);
/// * reconciles again on every resume (pending payments that cleared,
///   unfinished transactions, a stuck "Verifying…"), and checks whether the
///   free Plus trial ran out meanwhile;
/// * whenever the backend session is online for a (new) user, merges that
///   account's server entitlements and retries pending verifications, and
///   syncs the free Plus trial ([PlusTrialController.sync]);
/// * feeds the ad service what is owned **or** covered by a running Plus trial
///   ([adsOffProvider], [plusActiveProvider]), so every Plus perk works during
///   the trial and stops on time when it ends.
void startPurchases(ProviderContainer container) {
  final service = container.read(purchaseServiceProvider);
  unawaited(service.init());

  AppLifecycleListener(
    onResume: () {
      unawaited(service.reconcile());
      container.read(plusTrialProvider.notifier).onResume();
    },
  );

  container.listen<AsyncValue<BackendSession>>(sessionProvider, (_, next) {
    final s = next.value;
    if (s != null && s.isOnline) {
      unawaited(service.onSessionChanged(s.user!.id));
      unawaited(container.read(plusTrialProvider.notifier).sync());
    }
  });

  container.listen<bool>(
    adsOffProvider,
    (_, off) => container.read(adServiceProvider).setAdsRemoved(off || kForcePlus),
    fireImmediately: true,
  );
  container.listen<bool>(
    plusActiveProvider,
    (_, on) => container.read(adServiceProvider).setPlus(on || kForcePlus),
    fireImmediately: true,
  );
}
