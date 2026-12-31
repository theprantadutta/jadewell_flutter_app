import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/display/display_service.dart';
import 'app_providers.dart';
import 'data_providers.dart';
import 'platform_providers.dart';

/// Why the screen runs slower than the player asked.
enum RefreshHold {
  /// The phone's own display setting (realme/OPPO "Auto", Samsung "Standard")
  /// ignores what apps ask for.
  phone,
  batterySaver,
  heat,
}

@immutable
class RefreshRateState {
  const RefreshRateState({this.choice, this.rates, this.settling = false});

  /// The phone decides.
  static const auto = 0;

  /// The top rate, whatever it is: what "High refresh rate: on" used to mean.
  static const highest = 1000;

  /// [auto], a rate in Hz, or [highest]. Null until the settings have loaded.
  final int? choice;

  /// The last reading; null when the screen can't be read.
  final DisplayRates? rates;

  /// Just asked: the switch hasn't landed yet, so [rates] may be out of date.
  final bool settling;

  /// The rate asked for, always one of the screen's own; null for [auto].
  int? get wanted {
    final options = rates?.choices ?? const <int>[];
    final c = choice;
    if (c == null || c == auto || options.isEmpty) return null;
    return options.reduce((a, b) => (b - c).abs() < (a - c).abs() ? b : a);
  }

  /// Set when the player asked for more than the screen's lowest rate and the
  /// phone stays there.
  RefreshHold? get hold {
    final r = rates, w = wanted;
    if (r == null || w == null || settling || r.current <= 0) return null;
    if (w <= r.current + 1 || r.current > r.choices.first + 1) return null;
    if (r.hot) return RefreshHold.heat;
    return r.lowPower ? RefreshHold.batterySaver : RefreshHold.phone;
  }

  RefreshRateState copyWith({int? choice, DisplayRates? rates, bool? settling}) =>
      RefreshRateState(choice: choice ?? this.choice, rates: rates ?? this.rates, settling: settling ?? this.settling);
}

final refreshRateProvider = NotifierProvider<RefreshRateController, RefreshRateState>(RefreshRateController.new);

/// Settings → Refresh rate: the choice, what the screen does with it, and the
/// asking. The choice is this phone's, so it lives in shared preferences.
///
/// `PlatformBridge` applies it at start-up and on every resume (Android may
/// drop a window's preferred mode while the app is in the background).
class RefreshRateController extends Notifier<RefreshRateState> {
  static const prefsKey = 'refresh_rate_hz';

  /// A switch lands up to 800 ms after the request.
  static const settleTime = Duration(milliseconds: 900);

  int _run = 0;

  DisplayService get _display => ref.read(displayServiceProvider);

  SharedPreferences? get _prefs {
    try {
      return ref.read(sharedPreferencesProvider);
    } on Object {
      return null; // previews and widget tests without preferences
    }
  }

  @override
  RefreshRateState build() {
    final display = ref.watch(displayServiceProvider);
    if (!display.canControl) return const RefreshRateState(choice: RefreshRateState.auto);
    final changes = display.changes.listen((r) => state = state.copyWith(rates: r));
    ref.onDispose(changes.cancel);
    unawaited(Future.microtask(_read));

    final saved = _prefs?.getInt(prefsKey);
    if (saved != null) return RefreshRateState(choice: saved);
    // No choice yet: follow the switch this used to be (settings table). On
    // keeps the top rate, off keeps the phone's default.
    int? old(bool? high) => high == null ? null : (high ? RefreshRateState.highest : RefreshRateState.auto);
    ref.listen(settingsProvider.select((s) => s.value?.highRefreshRate), (_, high) {
      if (state.choice == null && high != null) state = state.copyWith(choice: old(high));
    });
    return RefreshRateState(choice: old(ref.read(settingsProvider).value?.highRefreshRate));
  }

  /// [hz] is one of the screen's rates, or [RefreshRateState.auto].
  Future<void> choose(int hz) async {
    state = state.copyWith(choice: hz, settling: true);
    unawaited(_prefs?.setInt(prefsKey, hz));
    await apply();
  }

  /// Asks for the chosen rate, then reads what came of it.
  Future<void> apply() async {
    if (!_display.canControl || state.choice == null) return;
    final run = ++_run;
    bool current() => ref.mounted && run == _run;
    // Which rate is meant depends on the screen (it may have changed).
    await _read();
    if (!current()) return;
    final wanted = state.wanted;
    await _display.request(wanted, highest: wanted != null && wanted == state.rates?.choices.last);
    if (!current()) return;
    await _read();
    await Future<void>.delayed(settleTime);
    if (!current()) return;
    await _read();
    if (current()) state = state.copyWith(settling: false);
  }

  Future<void> _read() async {
    if (!ref.mounted) return;
    final r = await _display.read();
    if (r != null && ref.mounted) state = state.copyWith(rates: r);
  }
}
