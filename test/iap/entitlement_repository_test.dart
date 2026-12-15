import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/db/app_database.dart';
import 'package:jadewell_flutter_app/data/repositories/entitlement_repository.dart';

void main() {
  final t0 = DateTime.utc(2026, 11, 16, 12);

  void contract(String name, EntitlementRepository Function() create, {Future<void> Function()? dispose}) {
    group(name, () {
      late EntitlementRepository repo;
      setUp(() => repo = create());
      if (dispose != null) tearDown(dispose);

      test('starts with nothing', () async {
        expect((await repo.read()).removeAds, isFalse);
      });

      test('grant → verify → revoke', () async {
        await repo.grant(EntitlementKind.removeAds, source: 'play');
        var e = await repo.read();
        expect(e.removeAds, isTrue);
        expect(e.isVerifiedFor(EntitlementKind.removeAds), isFalse);
        expect(e.source, 'play');

        await repo.markVerified(EntitlementKind.removeAds, at: t0);
        e = await repo.read();
        expect(e.removeAds, isTrue);
        expect(e.verifiedAt!.toUtc(), t0);

        // A replayed store grant keeps the verification.
        await repo.grant(EntitlementKind.removeAds, source: 'restore');
        expect((await repo.read()).verifiedAt!.toUtc(), t0);

        await repo.revoke(EntitlementKind.removeAds, source: 'server');
        e = await repo.read();
        expect(e.removeAds, isFalse);
        expect(e.verifiedAt, isNull);
      });

      test('server merge: true grants and verifies', () async {
        await repo.mergeServer(removeAds: true, plus: false, at: t0);
        final e = await repo.read();
        expect(e.removeAds, isTrue);
        expect(e.verifiedAt!.toUtc(), t0);
      });

      test('server merge: false revokes a verified grant (refund)', () async {
        await repo.markVerified(EntitlementKind.removeAds, at: t0);
        await repo.mergeServer(removeAds: false, plus: false, at: t0);
        expect((await repo.read()).removeAds, isFalse);
      });

      test('offline trust: false never revokes a store grant awaiting verification', () async {
        await repo.grant(EntitlementKind.removeAds, source: 'play');
        await repo.mergeServer(removeAds: false, plus: false, at: t0);
        expect((await repo.read()).removeAds, isTrue);
      });

      test('Plus: granted and verified on its own; either product removes ads', () async {
        await repo.grant(EntitlementKind.plus, source: 'play');
        var e = await repo.read();
        expect(e.plus, isTrue);
        expect(e.removeAds, isFalse);
        expect(e.adsRemoved, isTrue);
        expect(e.isVerifiedFor(EntitlementKind.plus), isFalse);

        await repo.markVerified(EntitlementKind.plus, at: t0);
        await repo.grant(EntitlementKind.removeAds, source: 'play');
        e = await repo.read();
        expect(e.plusVerifiedAt!.toUtc(), t0);
        expect(e.isVerifiedFor(EntitlementKind.removeAds), isFalse);

        await repo.revoke(EntitlementKind.plus, source: 'server');
        e = await repo.read();
        expect(e.plus, isFalse);
        expect(e.removeAds, isTrue, reason: 'refunding Plus keeps a bought Remove ads');
        expect(e.adsRemoved, isTrue);
      });

      test('server merge: plus implies remove_ads without granting the Remove ads product', () async {
        await repo.mergeServer(removeAds: true, plus: true, at: t0);
        var e = await repo.read();
        expect(e.plus, isTrue);
        expect(e.removeAds, isFalse);
        expect(e.adsRemoved, isTrue);

        // Plus refunded: both flags false on the server.
        await repo.mergeServer(removeAds: false, plus: false, at: t0);
        e = await repo.read();
        expect(e.plus, isFalse);
        expect(e.adsRemoved, isFalse);
      });

      test('server merge: Plus refunded but Remove ads bought keeps ads off', () async {
        await repo.markVerified(EntitlementKind.removeAds, at: t0);
        await repo.markVerified(EntitlementKind.plus, at: t0);
        await repo.mergeServer(removeAds: true, plus: false, at: t0);
        final e = await repo.read();
        expect(e.plus, isFalse);
        expect(e.removeAds, isTrue);
      });

      test('watch emits changes', () async {
        final seen = <bool>[];
        final sub = repo.watch().listen((e) => seen.add(e.removeAds));
        await pumpEventQueue();
        await repo.grant(EntitlementKind.removeAds, source: 'play');
        await pumpEventQueue();
        await repo.revoke(EntitlementKind.removeAds, source: 'server');
        await pumpEventQueue();
        await sub.cancel();
        expect(seen.first, isFalse);
        expect(seen, containsAllInOrder([false, true, false]));
      });
    });
  }

  contract('memory', MemoryEntitlementRepository.new);

  late AppDatabase db;
  contract(
    'drift',
    () {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      return DriftEntitlementRepository(db);
    },
    dispose: () => db.close(),
  );
}
