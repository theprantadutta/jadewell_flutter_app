import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jadewell_flutter_app/data/api/api_client.dart';
import 'package:jadewell_flutter_app/data/api/install_identity.dart';
import 'package:jadewell_flutter_app/data/api/purchases_api.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/platform/iap/purchase_service.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A scriptable store.
class FakeStore implements StoreAdapter {
  FakeStore({this.platform = 'android', this.connects = true, this.price = r'$0.99', this.plusPrice = r'$2.99'});

  @override
  final String platform;
  bool connects;
  Object? connectError;

  /// Remove ads' price; null = the store doesn't know the product.
  String? price;

  /// Plus' price; null = the store doesn't know the product.
  String? plusPrice;
  List<StorePurchase> owned = [];

  /// What requestPurchase does (default: nothing; the test emits events).
  FutureOr<void> Function(String productId)? onRequest;

  final requested = <String>[];
  final finished = <String>[];
  int syncs = 0;
  int connectCalls = 0;

  /// The billing service went away: every call fails until [connect] succeeds.
  bool dropped = false;

  void _needConnection() {
    if (dropped) throw const StoreFailure(StoreErrorKind.unavailable, code: 'not_prepared');
  }

  /// Runs before [ownedPurchases] answers (to hold a reconcile half-way).
  Future<void> Function()? beforeOwned;

  final _purchases = StreamController<StorePurchase>.broadcast();
  final _failures = StreamController<StoreFailure>.broadcast();

  void emit(StorePurchase p) => _purchases.add(p);
  void fail(StoreFailure f) => _failures.add(f);

  @override
  Stream<StorePurchase> get purchases => _purchases.stream;

  @override
  Stream<StoreFailure> get failures => _failures.stream;

  @override
  Future<bool> connect() async {
    connectCalls++;
    if (connectError != null) throw connectError!;
    if (connects) dropped = false;
    return connects;
  }

  @override
  Future<List<StoreProduct>> fetchProducts(List<String> productIds) async => [
    if (price != null && productIds.contains(ProductIds.removeAds))
      StoreProduct(id: ProductIds.removeAds, price: price!, priceMicros: 990000, currency: 'USD'),
    if (plusPrice != null && productIds.contains(ProductIds.plus))
      StoreProduct(id: ProductIds.plus, price: plusPrice!, priceMicros: 2990000, currency: 'USD'),
  ];

  @override
  Future<void> requestPurchase(String productId, {String? accountId}) async {
    _needConnection();
    requested.add(productId);
    await onRequest?.call(productId);
  }

  @override
  Future<void> finish(StorePurchase purchase) async => finished.add(purchase.identity);

  @override
  Future<List<StorePurchase>> ownedPurchases() async {
    _needConnection();
    final now = List.of(owned);
    await beforeOwned?.call();
    return now;
  }

  @override
  Future<void> syncWithStore() async => syncs++;

  @override
  Future<void> disconnect() async {}
}

StorePurchase androidPurchase({
  String productId = ProductIds.removeAds,
  String token = 'tok-1',
  StorePurchaseState state = StorePurchaseState.purchased,
  bool acknowledged = false,
  DateTime? at,
}) => StorePurchase(
  productId: productId,
  state: state,
  platform: 'android',
  purchaseToken: token,
  transactionId: 'GPA.1',
  acknowledged: acknowledged,
  purchasedAt: at,
);

StorePurchase iosPurchase({String tx = '2000001', DateTime? at, String productId = ProductIds.removeAds}) =>
    StorePurchase(
      productId: productId,
      state: StorePurchaseState.purchased,
      platform: 'ios',
      transactionId: tx,
      signedTransaction: 'jws.$tx',
      purchasedAt: at,
    );

/// The backend: path → (status, body). Records every request.
class FakeBackend {
  final Map<String, (int, Object?)> routes = {};
  final List<(String, String, Map<String, dynamic>?)> requests = [];

  int count(String path) => requests.where((r) => r.$2 == path).length;
  Map<String, dynamic>? lastBody(String path) => requests.lastWhere((r) => r.$2 == path).$3;

  http.Client get client => MockClient((req) async {
    final path = req.url.path.replaceFirst('/api/v1', '');
    requests.add((req.method, path, req.body.isEmpty ? null : jsonDecode(req.body) as Map<String, dynamic>));
    final (status, body) = routes[path] ?? (404, {'error': 'not found'});
    return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
  });

  void verifyReturns(String state, {bool removeAds = true, bool plus = false, int status = 200}) =>
      routes['/purchases/verify'] = (
        status,
        {
          'valid': state == 'verified',
          'product_id': ProductIds.removeAds,
          'state': state,
          'entitlements': {'remove_ads': removeAds, 'plus': plus},
        },
      );
}

Future<InstallIdentity> testIdentity() async {
  SharedPreferences.setMockInitialValues({});
  PackageInfo.setMockInitialValues(
    appName: 'Jadewell',
    packageName: 'com.pranta.jadewell',
    version: '1.0.0',
    buildNumber: '1',
    buildSignature: '',
  );
  return InstallIdentity.load();
}

PurchasesApi purchasesApi(FakeBackend backend, InstallIdentity identity) => PurchasesApi(
  ApiClient(
    baseUrl: 'https://api.test/api/v1',
    identity: identity,
    tokenProvider: () => 'jwt',
    httpClient: backend.client,
  ),
);

class RecordingAnalytics implements AnalyticsService {
  final events = <(String, Map<String, Object>)>[];
  List<String> get names => [for (final e in events) e.$1];

  @override
  Future<void> log(String event, [Map<String, Object> params = const {}]) async => events.add((event, params));

  @override
  Future<void> screen(String name) async {}
  @override
  Future<void> setUserProperty(String name, String? value) async => userProperties[name] = value;
  final userProperties = <String, String?>{};
}

/// A [PurchaseService] whose status the test drives.
class FakePurchaseService implements PurchaseService {
  FakePurchaseService([this._current = readyBoth]);

  StoreStatus _current;
  final _changes = StreamController<StoreStatus>.broadcast();
  RestoreOutcome restoreResult = RestoreOutcome.nothingToRestore;
  final bought = <String>[];
  int get buys => bought.length;
  int restores = 0;

  void set(StoreStatus s) {
    _current = s;
    _changes.add(s);
  }

  @override
  StoreStatus get current => _current;

  @override
  Stream<StoreStatus> get status => Stream.multi((c) {
    c.add(_current);
    final sub = _changes.stream.listen(c.add);
    c.onCancel = sub.cancel;
  });

  @override
  Future<void> init() async {}

  @override
  Future<void> buy(String productId) async => bought.add(productId);

  @override
  Future<RestoreOutcome> restore() async {
    restores++;
    return restoreResult;
  }

  @override
  Future<void> reconcile() async {}

  @override
  Future<void> onSessionChanged(String? backendUserId) async {}

  /// iOS trial product: whether the store "has" it, and what [buyPlusTrial] answers.
  @override
  bool plusTrialAvailable = false;
  bool trialPurchaseResult = true;
  int trialPurchases = 0;

  @override
  Future<bool> buyPlusTrial() async {
    trialPurchases++;
    return trialPurchaseResult;
  }

  @override
  Future<void> dispose() async {}
}

const removeAdsProduct = StoreProduct(id: ProductIds.removeAds, price: r'$0.99', priceMicros: 990000, currency: 'USD');
const plusProduct = StoreProduct(id: ProductIds.plus, price: r'$2.99', priceMicros: 2990000, currency: 'USD');
const bothProducts = {ProductIds.removeAds: removeAdsProduct, ProductIds.plus: plusProduct};
const readyBoth = StoreReady(products: bothProducts);
