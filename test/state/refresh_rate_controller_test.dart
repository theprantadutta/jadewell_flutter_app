import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/settings.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/platform/display/display_service.dart';
import 'package:jadewell_flutter_app/platform/display/display_service_impl.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/platform_bridge.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/state/refresh_rate_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Display implements DisplayService {
  final requests = <(int?, bool)>[];

  @override
  bool get canControl => true;
  @override
  Future<DisplayRates?> read() async => const DisplayRates(current: 60, max: 120, supported: [60, 90, 120]);
  @override
  Stream<DisplayRates> get changes => const Stream.empty();
  @override
  Future<void> request(int? hz, {bool highest = false}) async => requests.add((hz, highest));
  @override
  Future<bool> openSettings() async => true;
}

void main() {
  test('a rate the phone hides from apps is still named (Galaxy A24)', () {
    // Settings > Motion smoothness > Standard, High, and Adaptive.
    final standard = RefreshRateDisplayService.ratesFor(60, open: [60], all: [60, 90]);
    expect([standard.choices, standard.locked, standard.canChoose], [[60, 90], true, true]);
    final high = RefreshRateDisplayService.ratesFor(90, open: [90], all: [60, 90]);
    expect([high.choices, high.locked, high.canChoose], [[90], true, true]);
    final adaptive = RefreshRateDisplayService.ratesFor(90, open: [60, 90], all: [60, 90]);
    expect([adaptive.choices, adaptive.locked, adaptive.canChoose], [[60, 90], false, true]);
    // A 60 Hz tablet has nothing to offer.
    expect(RefreshRateDisplayService.ratesFor(60, open: [60], all: [60]).canChoose, isFalse);
  });

  test('rates to choose from: whole Hz, once each, from 60 up', () {
    const r = DisplayRates(current: 60, max: 119.88, supported: [24, 48, 59.94, 60, 90, 119.88]);
    expect(r.choices, [60, 90, 120]);
    expect(r.canChoose, isTrue);
    expect(const DisplayRates(current: 60, max: 60, supported: [48, 60]).canChoose, isFalse);
  });

  test('held back only when more was asked for and the screen stays at its lowest rate', () {
    RefreshHold? hold(int choice, double current, {bool lowPower = false, bool hot = false, bool settling = false}) =>
        RefreshRateState(
          choice: choice,
          settling: settling,
          rates: DisplayRates(
            current: current,
            max: 120,
            supported: const [48, 60, 90, 120],
            lowPower: lowPower,
            hot: hot,
          ),
        ).hold;
    expect(hold(120, 60), RefreshHold.phone);
    expect(hold(RefreshRateState.highest, 60), RefreshHold.phone);
    expect(hold(120, 60, lowPower: true), RefreshHold.batterySaver);
    expect(hold(120, 60, lowPower: true, hot: true), RefreshHold.heat);
    expect(hold(120, 60, settling: true), isNull);
    expect(hold(120, 120, lowPower: true), isNull);
    expect(hold(60, 60), isNull);
    expect(hold(RefreshRateState.auto, 60, lowPower: true), isNull);
    expect(hold(120, 0), isNull);
  });

  group('what is asked for at start-up and on resume', () {
    Future<List<(int?, bool)>> run(WidgetTester tester, {required bool oldSwitch, int? saved}) async {
      SharedPreferences.setMockInitialValues({'refresh_rate_hz': ?saved});
      final prefs = await SharedPreferences.getInstance();
      final display = _Display();
      final settings = MemorySettingsRepository();
      await settings.write(AppSettings(highRefreshRate: oldSwitch));
      final container = ProviderContainer(
        overrides: [
          displayServiceProvider.overrideWithValue(display),
          settingsRepositoryProvider.overrideWithValue(settings),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      // The part of PlatformBridge under test, with everything else a no-op.
      final bridge = PlatformBridge.start(container);
      await tester.pump(const Duration(seconds: 1));
      final first = [...display.requests];
      for (final s in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump(const Duration(seconds: 1));
      expect(display.requests, [...first, ...first], reason: 'asked again on resume');
      bridge.dispose();
      container.dispose();
      await tester.pump(const Duration(seconds: 1));
      return first;
    }

    testWidgets('the old switch on keeps the top rate', (tester) async {
      expect(await run(tester, oldSwitch: true), [(120, true)]);
    });
    testWidgets('the old switch off keeps the default', (tester) async {
      expect(await run(tester, oldSwitch: false), [(null, false)]);
    });
    testWidgets('a saved choice wins over the old switch', (tester) async {
      expect(await run(tester, oldSwitch: true, saved: 90), [(90, false)]);
      expect(await run(tester, oldSwitch: true, saved: 0), [(null, false)]);
    });
    testWidgets('a saved rate this screen lacks becomes the nearest one', (tester) async {
      expect(await run(tester, oldSwitch: false, saved: 144), [(120, true)]);
    });
  });
}
