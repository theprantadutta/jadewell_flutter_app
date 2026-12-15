import 'dart:async';

import '../db/app_database.dart';
import '../db/daos/entitlements_dao.dart';

/// The two one-time products (docs/IAP.md). Plus includes everything Remove
/// ads does.
enum EntitlementKind {
  /// `com.pranta.jadewell.remove_ads`: no forced ads.
  removeAds,

  /// `com.pranta.jadewell.plus`: no forced ads, and the rewarded perks
  /// without watching a video.
  plus,
}

/// What the player owns. The local row is the truth the app acts on: a
/// product is granted the moment the store confirms its purchase, stamped
/// verified once our backend confirms it, and revoked only on a server
/// verdict (refund / invalid). Offline, the local value is trusted as is.
class Entitlement {
  const Entitlement({
    this.removeAds = false,
    this.plus = false,
    this.source,
    this.verifiedAt,
    this.plusVerifiedAt,
  });

  static const none = Entitlement();

  /// The Remove ads product itself. Use [adsRemoved] to decide on ads.
  final bool removeAds;

  /// Jadewell Plus.
  final bool plus;

  /// Who last wrote it: `play`, `app_store`, `restore`, `server`.
  final String? source;

  /// When the backend last confirmed Remove ads; null = store-confirmed only.
  final DateTime? verifiedAt;

  /// When the backend last confirmed Plus; null = store-confirmed only.
  final DateTime? plusVerifiedAt;

  /// No interstitials / app open ads: either product does that.
  bool get adsRemoved => removeAds || plus;

  bool owns(EntitlementKind kind) => switch (kind) {
        EntitlementKind.removeAds => removeAds,
        EntitlementKind.plus => plus,
      };

  DateTime? verifiedAtOf(EntitlementKind kind) => switch (kind) {
        EntitlementKind.removeAds => verifiedAt,
        EntitlementKind.plus => plusVerifiedAt,
      };

  bool isVerifiedFor(EntitlementKind kind) => verifiedAtOf(kind) != null;

  @override
  bool operator ==(Object other) =>
      other is Entitlement &&
      other.removeAds == removeAds &&
      other.plus == plus &&
      other.source == source &&
      other.verifiedAt == verifiedAt &&
      other.plusVerifiedAt == plusVerifiedAt;

  @override
  int get hashCode => Object.hash(removeAds, plus, source, verifiedAt, plusVerifiedAt);

  @override
  String toString() =>
      'Entitlement(removeAds: $removeAds, plus: $plus, source: $source, verifiedAt: $verifiedAt, plusVerifiedAt: $plusVerifiedAt)';
}

abstract interface class EntitlementRepository {
  Stream<Entitlement> watch();
  Future<Entitlement> read();

  /// The store confirmed a purchase (or restore) of [kind]. Keeps an
  /// existing verification time.
  Future<void> grant(EntitlementKind kind, {required String source});

  /// The backend confirmed [kind].
  Future<void> markVerified(EntitlementKind kind, {required DateTime at, String source = 'server'});

  /// The backend reported a refund of [kind], or refused its receipt.
  Future<void> revoke(EntitlementKind kind, {required String source});

  /// Merges an authoritative server answer (`GET purchases/entitlements`,
  /// `POST purchases/restore`), per product: true → granted and verified;
  /// false → revoked only if the local grant was itself server-verified (a
  /// store-confirmed grant still waiting for verification is kept).
  ///
  /// The server reports `remove_ads: true` for every Plus owner (Plus
  /// implies it), so `remove_ads` only grants the Remove ads product when
  /// `plus` is false: a Plus-only buyer refunded later loses ads-free too.
  Future<void> mergeServer({required bool removeAds, required bool plus, required DateTime at});

  /// Account deletion: forgets the local entitlements. Store-owned products
  /// come back through Restore (or the next store reconcile).
  Future<void> clear();
}

/// Shared merge rule for both implementations.
Future<void> _merge(EntitlementRepository repo, {required bool removeAds, required bool plus, required DateTime at}) async {
  Future<void> apply(EntitlementKind kind, bool value) async {
    if (value) {
      await repo.markVerified(kind, at: at);
      return;
    }
    final current = await repo.read();
    if (current.owns(kind) && current.isVerifiedFor(kind)) await repo.revoke(kind, source: 'server');
  }

  await apply(EntitlementKind.plus, plus);
  // remove_ads is implied by plus: only its false (refund) or a remove_ads
  // without plus says anything about the Remove ads product itself.
  if (!plus || !removeAds) await apply(EntitlementKind.removeAds, removeAds);
}

/// Drift-backed (the `entitlements` table via [EntitlementsDao]).
class DriftEntitlementRepository implements EntitlementRepository {
  DriftEntitlementRepository(AppDatabase db) : _dao = db.entitlementsDao;

  final EntitlementsDao _dao;

  static Entitlement _fromRow(EntitlementsRow? r) => r == null
      ? Entitlement.none
      : Entitlement(
          removeAds: r.removeAds,
          plus: r.plus,
          source: r.source,
          verifiedAt: r.verifiedAt,
          plusVerifiedAt: r.plusVerifiedAt,
        );

  @override
  Stream<Entitlement> watch() => _dao.select(_dao.entitlementsTable).watchSingleOrNull().map(_fromRow).distinct();

  @override
  Future<Entitlement> read() async => _fromRow(await _dao.read());

  Future<void> _set(EntitlementKind kind, bool value, {required String source, DateTime? verifiedAt}) => switch (kind) {
        EntitlementKind.removeAds => _dao.setRemoveAds(value, source: source, verifiedAt: verifiedAt),
        EntitlementKind.plus => _dao.setPlus(value, source: source, verifiedAt: verifiedAt),
      };

  @override
  Future<void> grant(EntitlementKind kind, {required String source}) async {
    final current = await read();
    await _set(kind, true, source: source, verifiedAt: current.owns(kind) ? current.verifiedAtOf(kind) : null);
  }

  @override
  Future<void> markVerified(EntitlementKind kind, {required DateTime at, String source = 'server'}) =>
      _set(kind, true, source: source, verifiedAt: at);

  @override
  Future<void> revoke(EntitlementKind kind, {required String source}) => _set(kind, false, source: source);

  @override
  Future<void> mergeServer({required bool removeAds, required bool plus, required DateTime at}) =>
      _merge(this, removeAds: removeAds, plus: plus, at: at);

  @override
  Future<void> clear() => _dao.clear();
}

/// In-memory (tests, previews).
class MemoryEntitlementRepository implements EntitlementRepository {
  MemoryEntitlementRepository([Entitlement initial = Entitlement.none]) : _value = initial;

  Entitlement _value;
  final _changes = StreamController<Entitlement>.broadcast();

  void _set(EntitlementKind kind, bool value, {required String source, DateTime? verifiedAt}) {
    final v = _value;
    _value = switch (kind) {
      EntitlementKind.removeAds => Entitlement(
          removeAds: value,
          plus: v.plus,
          source: source,
          verifiedAt: value ? verifiedAt : null,
          plusVerifiedAt: v.plusVerifiedAt,
        ),
      EntitlementKind.plus => Entitlement(
          removeAds: v.removeAds,
          plus: value,
          source: source,
          verifiedAt: v.verifiedAt,
          plusVerifiedAt: value ? verifiedAt : null,
        ),
    };
    _changes.add(_value);
  }

  @override
  Stream<Entitlement> watch() async* {
    yield _value;
    yield* _changes.stream;
  }

  @override
  Future<Entitlement> read() async => _value;

  @override
  Future<void> grant(EntitlementKind kind, {required String source}) async =>
      _set(kind, true, source: source, verifiedAt: _value.owns(kind) ? _value.verifiedAtOf(kind) : null);

  @override
  Future<void> markVerified(EntitlementKind kind, {required DateTime at, String source = 'server'}) async =>
      _set(kind, true, source: source, verifiedAt: at);

  @override
  Future<void> revoke(EntitlementKind kind, {required String source}) async => _set(kind, false, source: source);

  @override
  Future<void> mergeServer({required bool removeAds, required bool plus, required DateTime at}) =>
      _merge(this, removeAds: removeAds, plus: plus, at: at);

  @override
  Future<void> clear() async {
    _value = Entitlement.none;
    _changes.add(_value);
  }
}
