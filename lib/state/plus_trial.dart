import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api/purchases_api.dart';
import '../platform/analytics/analytics_service.dart';
import 'app_providers.dart' show sharedPreferencesProvider;
import 'entitlement_providers.dart';
import 'platform_providers.dart' show analyticsProvider;
import 'session_controller.dart';

/// The free Jadewell Plus trial (docs/IAP.md, "Plus trial"): every Plus perk for
/// [kPlusTrialLength] from the moment the player opts in, once.
///
/// Plus is a one-time product and neither store offers free trials for one-time
/// products, so the backend keeps the clock per account (`POST /purchases/trial`)
/// and the device keeps its own copy: the trial works offline, survives restarts,
/// and is never offered twice on this device (even to a new guest). The server's
/// times win whenever it answers. On iOS the start first goes through the free
/// trial product (App Store guideline 3.1.1, `PurchaseService.buyPlusTrial`).
const kPlusTrialLength = Duration(days: 3);

@immutable
class PlusTrial {
  const PlusTrial({this.startedAt, this.endsAt, this.startUnsynced = false, this.endOfferShown = false});

  static const none = PlusTrial();

  /// When the trial started / ends (UTC). Null = never started on this device or account.
  final DateTime? startedAt;
  final DateTime? endsAt;

  /// Started on the device but the backend has not confirmed it yet (offline,
  /// no session): pushed on the next sync.
  final bool startUnsynced;

  /// The one "Your Plus trial ended" offer was shown (never again).
  final bool endOfferShown;

  bool get used => startedAt != null;

  bool isActive(DateTime now) => endsAt != null && now.isBefore(endsAt!);

  bool hasEnded(DateTime now) => endsAt != null && !now.isBefore(endsAt!);

  /// Whole days left, rounded up (2 days 1 hour → 3); 0 once ended.
  int daysLeft(DateTime now) {
    if (!isActive(now)) return 0;
    final left = endsAt!.difference(now);
    return (left.inMinutes / Duration.minutesPerDay).ceil();
  }

  PlusTrial copyWith({DateTime? startedAt, DateTime? endsAt, bool? startUnsynced, bool? endOfferShown}) => PlusTrial(
    startedAt: startedAt ?? this.startedAt,
    endsAt: endsAt ?? this.endsAt,
    startUnsynced: startUnsynced ?? this.startUnsynced,
    endOfferShown: endOfferShown ?? this.endOfferShown,
  );

  @override
  bool operator ==(Object other) =>
      other is PlusTrial &&
      other.startedAt == startedAt &&
      other.endsAt == endsAt &&
      other.startUnsynced == startUnsynced &&
      other.endOfferShown == endOfferShown;

  @override
  int get hashCode => Object.hash(startedAt, endsAt, startUnsynced, endOfferShown);
}

/// Device copy of the trial.
abstract interface class PlusTrialStore {
  PlusTrial read();
  Future<void> write(PlusTrial t);
}

/// In memory (tests, previews).
class MemoryPlusTrialStore implements PlusTrialStore {
  MemoryPlusTrialStore([this._value = PlusTrial.none]);

  PlusTrial _value;

  @override
  PlusTrial read() => _value;

  @override
  Future<void> write(PlusTrial t) async => _value = t;
}

/// SharedPreferences, like the other device-only state.
class PrefsPlusTrialStore implements PlusTrialStore {
  PrefsPlusTrialStore(this._prefs);

  final SharedPreferences _prefs;

  static const _started = 'jw.plus_trial.started_at';
  static const _ends = 'jw.plus_trial.ends_at';
  static const _unsynced = 'jw.plus_trial.start_unsynced';
  static const _offerShown = 'jw.plus_trial.end_offer_shown';

  @override
  PlusTrial read() {
    DateTime? at(String key) {
      final v = _prefs.getString(key);
      return v == null ? null : DateTime.tryParse(v)?.toUtc();
    }

    return PlusTrial(
      startedAt: at(_started),
      endsAt: at(_ends),
      startUnsynced: _prefs.getBool(_unsynced) ?? false,
      endOfferShown: _prefs.getBool(_offerShown) ?? false,
    );
  }

  @override
  Future<void> write(PlusTrial t) async {
    Future<void> put(String key, DateTime? v) =>
        v == null ? _prefs.remove(key) : _prefs.setString(key, v.toUtc().toIso8601String());
    await put(_started, t.startedAt);
    await put(_ends, t.endsAt);
    await _prefs.setBool(_unsynced, t.startUnsynced);
    await _prefs.setBool(_offerShown, t.endOfferShown);
  }
}

/// What [PlusTrialController.start] did.
enum PlusTrialStartResult {
  /// The trial is running now.
  started,

  /// The player closed the App Store's free-trial sheet (iOS), or it failed.
  cancelled,

  /// Nothing to start: already used, or Plus is owned.
  notEligible,
}

final plusTrialStoreProvider = Provider<PlusTrialStore>(
  (ref) => PrefsPlusTrialStore(ref.watch(sharedPreferencesProvider)),
);

/// The clock, injectable for tests.
final plusTrialClockProvider = Provider<DateTime Function()>(
  (ref) =>
      () => DateTime.now().toUtc(),
);

/// Whether the device starts the trial through the App Store's free product.
final plusTrialViaStoreProvider = Provider<bool>((ref) => defaultTargetPlatform == TargetPlatform.iOS);

final plusTrialProvider = NotifierProvider<PlusTrialController, PlusTrial>(PlusTrialController.new);

class PlusTrialController extends Notifier<PlusTrial> {
  Timer? _endTimer;
  bool _syncing = false;

  DateTime _now() => ref.read(plusTrialClockProvider)();

  @override
  PlusTrial build() {
    ref.onDispose(() => _endTimer?.cancel());
    final t = ref.read(plusTrialStoreProvider).read();
    _scheduleEnd(t);
    return t;
  }

  /// The trial button may be offered: never used here, Plus not owned, and on
  /// iOS the store has the free trial product.
  bool canStart({required bool ownsPlus, required bool storeHasTrial}) =>
      !state.used && !ownsPlus && (!ref.read(plusTrialViaStoreProvider) || storeHasTrial);

  /// The player tapped "Start free trial".
  Future<PlusTrialStartResult> start() async {
    if (state.used || ref.read(entitlementProvider).plus) return PlusTrialStartResult.notEligible;
    if (ref.read(plusTrialViaStoreProvider)) {
      final delivered = await ref.read(purchaseServiceProvider).buyPlusTrial();
      if (!ref.mounted) return PlusTrialStartResult.cancelled;
      if (!delivered) return PlusTrialStartResult.cancelled;
      if (state.used) return PlusTrialStartResult.notEligible; // a sync landed meanwhile
    }
    final now = _now();
    await _set(PlusTrial(startedAt: now, endsAt: now.add(kPlusTrialLength), startUnsynced: true));
    _log(AnalyticsEvents.plusTrialStart, {'platform': ref.read(plusTrialViaStoreProvider) ? 'ios' : 'android'});
    unawaited(sync());
    return PlusTrialStartResult.started;
  }

  /// The app is in front again: look at the clock. [_endTimer] stands still
  /// while the phone sleeps, so on its own it could end the trial hours late.
  void onResume() {
    _scheduleEnd(state);
    ref.read(plusTrialTickProvider.notifier).bump();
  }

  /// Push an unconfirmed start, or pull the account's trial (another device, a
  /// reinstall, a sign-in). Needs an online backend session; quietly does
  /// nothing otherwise (retried on the next session change).
  Future<void> sync() async {
    if (_syncing) return;
    _syncing = true;
    try {
      final session = ref.read(sessionProvider).value;
      if (session == null || !session.isOnline) return;
      final api = ref.read(purchasesApiProvider);
      final pushing = state.startUnsynced;
      final r = pushing ? await api.startTrial() : await api.entitlements();
      if (!r.isSuccess || !ref.mounted) return;
      await _adoptServer(r.value!, pushed: pushing);
    } on Object catch (e) {
      debugPrint('plus trial: sync failed: $e');
    } finally {
      _syncing = false;
    }
  }

  /// The server's answer wins: its times replace the device's. A server with no
  /// trial for this account leaves a device trial alone (the device rule is
  /// stricter: once per device, even across accounts).
  Future<void> _adoptServer(ServerEntitlements s, {required bool pushed}) async {
    final start = s.plusTrialStartedAt;
    final end = s.plusTrialEndsAt;
    if (start != null && end != null) {
      await _set(state.copyWith(startedAt: start, endsAt: end, startUnsynced: false));
    } else if (pushed) {
      // The server declined (the account owns Plus): nothing left to push.
      await _set(state.copyWith(startUnsynced: false));
    }
  }

  /// Whether Home should show the one "Your Plus trial ended" offer now.
  bool shouldOfferAfterEnd() => state.hasEnded(_now()) && !state.endOfferShown && !ref.read(entitlementProvider).plus;

  Future<void> markEndOfferShown() => _set(state.copyWith(endOfferShown: true));

  void _log(String event, Map<String, Object> params) => unawaited(ref.read(analyticsProvider).log(event, params));

  Future<void> _set(PlusTrial t) async {
    if (t != state) state = t;
    _scheduleEnd(t);
    await ref.read(plusTrialStoreProvider).write(t);
  }

  /// Re-emit when the trial runs out, so the perks stop on time.
  void _scheduleEnd(PlusTrial t) {
    _endTimer?.cancel();
    if (!t.isActive(_now())) return;
    final left = t.endsAt!.difference(_now());
    _endTimer = Timer(left + const Duration(seconds: 1), () {
      ref.read(plusTrialTickProvider.notifier).bump();
    });
  }
}

/// Bumped when a running trial ends and on every resume, so time-based providers re-evaluate.
final plusTrialTickProvider = NotifierProvider<_Tick, int>(_Tick.new);

class _Tick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// The trial is running right now.
final plusTrialActiveProvider = Provider<bool>((ref) {
  ref.watch(plusTrialTickProvider);
  return ref.watch(plusTrialProvider).isActive(ref.watch(plusTrialClockProvider)());
});

/// Plus perks are on: owned, or the free trial is running.
final plusActiveProvider = Provider<bool>(
  (ref) => ref.watch(entitlementProvider).plus || ref.watch(plusTrialActiveProvider),
);

/// No forced ads: Remove ads or Plus owned, or the free Plus trial is running.
final adsOffProvider = Provider<bool>(
  (ref) => ref.watch(entitlementProvider).adsRemoved || ref.watch(plusTrialActiveProvider),
);
