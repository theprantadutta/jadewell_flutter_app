import 'api_client.dart';
import 'api_result.dart';

/// One store purchase as the backend needs to see it. Android sends the Play
/// purchase token; iOS sends the StoreKit 2 transaction id and its signed
/// transaction (JWS). Field names are the wire names, and also the keys of
/// the persisted verify-later queue.
class PurchaseReceipt {
  const PurchaseReceipt({
    required this.platform,
    required this.productId,
    this.purchaseToken,
    this.transactionId,
    this.signedTransaction,
    this.priceMicros,
    this.currency,
  });

  factory PurchaseReceipt.fromJson(Map<String, dynamic> j) => PurchaseReceipt(
        platform: j['platform'] as String,
        productId: j['product_id'] as String,
        purchaseToken: j['purchase_token'] as String?,
        transactionId: j['transaction_id'] as String?,
        signedTransaction: j['signed_transaction'] as String?,
        priceMicros: (j['price_micros'] as num?)?.toInt(),
        currency: j['currency'] as String?,
      );

  /// `android` or `ios`.
  final String platform;
  final String productId;

  /// Android only.
  final String? purchaseToken;

  /// iOS only.
  final String? transactionId;

  /// iOS only: the JWS the backend verifies against Apple's certificates.
  final String? signedTransaction;

  /// The price the store showed for the product, in micros (Play Billing
  /// `priceAmountMicros`), and its ISO 4217 [currency]. Optional: Play's
  /// purchase record has no price, so the backend's revenue figures need it
  /// from the client; Apple's signed transaction carries its own (the store
  /// always wins). Sent only when known.
  final int? priceMicros;
  final String? currency;

  /// Stable key for de-duplicating the same purchase across replays.
  String get key => purchaseToken ?? transactionId ?? signedTransaction ?? productId;

  Map<String, dynamic> toJson() => {
        'platform': platform,
        'product_id': productId,
        'purchase_token': purchaseToken,
        'transaction_id': transactionId,
        'signed_transaction': signedTransaction,
        'price_micros': ?priceMicros,
        'currency': ?currency,
      };
}

/// The backend's verdict on one receipt.
enum ReceiptState { verified, pending, refunded, invalid }

/// The account's entitlements as the backend reports them. `removeAds` is
/// true for every Plus owner too (Plus implies it).
class ServerEntitlements {
  const ServerEntitlements({required this.removeAds, this.plus = false, this.plusTrialStartedAt, this.plusTrialEndsAt});

  factory ServerEntitlements.fromJson(Map<String, dynamic> j) => ServerEntitlements(
        removeAds: j['remove_ads'] as bool,
        plus: j['plus'] as bool? ?? false,
        plusTrialStartedAt: _time(j['plus_trial_started_at']),
        plusTrialEndsAt: _time(j['plus_trial_ends_at']),
      );

  static DateTime? _time(Object? v) => v is String ? DateTime.tryParse(v)?.toUtc() : null;

  final bool removeAds;
  final bool plus;

  /// The account's free Plus trial (docs/IAP.md, "Plus trial"), server clock; both
  /// null when the account never started one. Not ownership: [plus] stays false.
  final DateTime? plusTrialStartedAt;
  final DateTime? plusTrialEndsAt;

  bool get any => removeAds || plus;
}

class VerifyResponse {
  const VerifyResponse({required this.valid, required this.state, this.entitlements});

  factory VerifyResponse.fromJson(Map<String, dynamic> j) {
    final ent = j['entitlements'];
    return VerifyResponse(
      valid: j['valid'] as bool? ?? false,
      state: ReceiptState.values.asNameMap()[j['state'] as String? ?? ''] ??
          ((j['valid'] as bool? ?? false) ? ReceiptState.verified : ReceiptState.invalid),
      entitlements: ent is Map<String, dynamic> && ent['remove_ads'] is bool ? ServerEntitlements.fromJson(ent) : null,
    );
  }

  final bool valid;
  final ReceiptState state;

  /// The account's entitlements after this verify, when sent.
  final ServerEntitlements? entitlements;
}

/// `/purchases/*` (backend contract in docs/IAP.md). Every call returns an
/// [ApiResult]; the purchase service decides what a failure means (a 404
/// while the backend lacks the endpoint is "verify later", never a refusal).
class PurchasesApi {
  PurchasesApi(this._client);

  final ApiClient _client;

  Future<ApiResult<VerifyResponse>> verify(PurchaseReceipt receipt) async =>
      _parse(await _client.post('/purchases/verify', body: receipt.toJson()), VerifyResponse.fromJson);

  /// The account's entitlements after the server re-checked [receipts].
  Future<ApiResult<ServerEntitlements>> restore(String platform, List<PurchaseReceipt> receipts) async => _parse(
        await _client.post('/purchases/restore', body: {
          'platform': platform,
          'purchases': [for (final r in receipts) r.toJson()],
        }),
        _entitlements,
      );

  /// Starts the account's free 3-day Plus trial (once per account, server clock;
  /// idempotent) and answers the entitlements with the trial times.
  Future<ApiResult<ServerEntitlements>> startTrial() async =>
      _parse(await _client.post('/purchases/trial'), _entitlements);

  /// The signed-in account's entitlements (e.g. after signing in on a new device).
  Future<ApiResult<ServerEntitlements>> entitlements() async =>
      _parse(await _client.get('/purchases/entitlements'), _entitlements);

  static ServerEntitlements _entitlements(Map<String, dynamic> j) =>
      ServerEntitlements.fromJson(j['entitlements'] as Map<String, dynamic>);

  static ApiResult<T> _parse<T>(ApiResult<Map<String, dynamic>> raw, T Function(Map<String, dynamic>) parse) {
    if (!raw.isSuccess) return ApiResult.failed(raw.failure!, statusCode: raw.statusCode, message: raw.message);
    try {
      return ApiResult.success(parse(raw.value!), statusCode: raw.statusCode);
    } on Object {
      return ApiResult.failed(ApiFailure.badResponse, statusCode: raw.statusCode);
    }
  }
}
