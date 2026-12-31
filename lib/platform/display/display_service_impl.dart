import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:refresh_rate/refresh_rate.dart';

import 'display_service.dart';

/// [DisplayService] on `package:refresh_rate` and MainActivity's
/// `jadewell/display` channel.
///
/// Android has two ways to ask, and phones differ in which they follow, so a
/// chosen rate goes out both ways: MainActivity prefers the display mode with
/// exactly that rate for the window, and the plugin votes on the Flutter
/// surface (`Surface.setFrameRate`, API 30+). The lowest rate has no vote: the
/// window's mode alone holds a phone at 60 Hz. Other platforms only read.
class RefreshRateDisplayService implements DisplayService {
  static const _channel = MethodChannel('jadewell/display');

  /// The plugin's release call has been seen never to complete (Galaxy A24).
  static const _limit = Duration(seconds: 2);

  @override
  bool get canControl => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<DisplayRates?> read() async {
    try {
      return await _rates(await RefreshRate.refresh().timeout(_limit));
    } catch (e) {
      debugPrint('display: read failed: $e');
      return null;
    }
  }

  @override
  Stream<DisplayRates> get changes => canControl ? RefreshRate.onChanged.asyncMap(_rates) : const Stream.empty();

  static Future<DisplayRates> _rates(DisplayInfo i) async {
    var all = const <double>[];
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        all = await _channel.invokeListMethod<double>('rates').timeout(_limit) ?? const [];
      } catch (e) {
        debugPrint('display: screen rates not read: $e');
      }
    }
    return ratesFor(i.currentRate, open: i.supportedRates, all: all).copyWith(
      lowPower: i.isLowPowerMode ?? false,
      hot: i.thermalState == ThermalState.serious || i.thermalState == ThermalState.critical,
    );
  }

  /// [open]: the rates the phone lets apps use now. [all]: the screen's own.
  /// A rate below the open ones is left out: with the phone set to High,
  /// nothing the app asks for brings the screen down.
  @visibleForTesting
  static DisplayRates ratesFor(double current, {required List<double> open, required List<double> all}) {
    final lowest = open.isEmpty ? current : open.reduce(math.min);
    final hidden = [
      for (final r in all)
        if (!open.any((o) => (o - r).abs() < 1)) r,
    ];
    final supported = [...open, ...hidden.where((r) => r > lowest)]..sort();
    return DisplayRates(
      current: current,
      max: supported.isEmpty ? 0 : supported.last,
      supported: supported,
      locked: hidden.any((r) => r.round() >= 60),
    );
  }

  @override
  Future<void> request(int? hz, {bool highest = false}) async {
    if (!canControl) return;
    // First and on its own, so a stuck plugin call can't hold it up.
    await _prefer(hz);
    try {
      final r = await switch (hz) {
        final int hz when highest || hz > 60 =>
          highest ? RefreshRate.preferMax() : RefreshRate.matchContent(hz.toDouble()),
        _ => RefreshRate.disable(),
      }.timeout(_limit);
      debugPrint('display: asked for ${hz ?? 'the default'}: ${r.status.name} via ${r.backend}');
    } catch (e) {
      // An unsupported device is not an error worth surfacing.
      debugPrint('display: request failed: $e');
    }
  }

  Future<void> _prefer(int? hz) async {
    try {
      await _channel.invokeMethod<void>('prefer', hz ?? 0).timeout(_limit);
    } catch (e) {
      debugPrint('display: window mode not set: $e');
    }
  }

  @override
  Future<bool> openSettings() async {
    if (!canControl) return false;
    try {
      return await _channel.invokeMethod<bool>('openSettings') ?? false;
    } catch (e) {
      debugPrint('display: settings not opened: $e');
      return false;
    }
  }
}
