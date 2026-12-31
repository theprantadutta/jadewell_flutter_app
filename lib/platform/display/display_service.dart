/// What the screen can do and what it is doing now.
class DisplayRates {
  const DisplayRates({
    required this.current,
    required this.max,
    this.supported = const [],
    this.locked = false,
    this.lowPower = false,
    this.hot = false,
  });

  /// The rate the display is running at right now, in Hz (0 = unknown).
  final double current;

  /// The fastest rate at the current resolution, in Hz (0 = unknown).
  final double max;

  /// Every rate the player can end up with at the current resolution,
  /// ascending; some may need the phone's own setting changed ([locked]).
  final List<double> supported;

  /// The phone's display setting allows only some of the screen's rates
  /// (Samsung "Standard" and "High" pin one).
  final bool locked;

  /// Battery saver is on; the OS may hold the display at its base rate.
  final bool lowPower;

  /// Hot enough for the OS to hold the display down (Android SEVERE and up;
  /// a phone in normal use already reports the lighter states).
  final bool hot;

  DisplayRates copyWith({bool? lowPower, bool? hot}) => DisplayRates(
    current: current,
    max: max,
    supported: supported,
    locked: locked,
    lowPower: lowPower ?? this.lowPower,
    hot: hot ?? this.hot,
  );

  /// The rates to choose from, ascending, in whole Hz (59.94 is sold as 60).
  /// Rates under 60 exist for video and idle screens, so they aren't offered.
  List<int> get choices => {
    for (final r in supported)
      if (r.round() >= 60) r.round(),
  }.toList()..sort();

  /// The screen goes faster than 60 Hz, so there is something to say about it.
  bool get canChoose => choices.isNotEmpty && choices.last > 61;
}

/// The display's refresh rate (Settings → Refresh rate).
///
/// Flutter never asks Android for more than the default, so many 90/120 Hz
/// phones run Jadewell at 60 Hz until [request] asks for another rate. That is
/// a request, not a guarantee: battery saver, heat and the phone's own display
/// settings still decide. Jadewell is built and profiled for 60 Hz
/// (docs/PERFORMANCE.md); faster is the player's choice.
abstract interface class DisplayService {
  /// Whether this platform lets the app change the rate (Android 6+ only;
  /// iOS keeps its own cadence).
  bool get canControl;

  /// Reads the display now; null when it can't be read.
  Future<DisplayRates?> read();

  /// A new reading whenever the rate, battery saver or heat changes.
  Stream<DisplayRates> get changes;

  /// Asks for [hz], one of [DisplayRates.choices] ([highest] when it is the
  /// top one), or hands the choice back to the OS (null). Never throws and
  /// always completes. The switch itself lands up to a second later.
  Future<void> request(int? hz, {bool highest = false});

  /// Opens the phone's display settings; false when that isn't possible.
  Future<bool> openSettings();
}

class NoOpDisplay implements DisplayService {
  const NoOpDisplay();
  @override
  bool get canControl => false;
  @override
  Future<DisplayRates?> read() async => null;
  @override
  Stream<DisplayRates> get changes => const Stream.empty();
  @override
  Future<void> request(int? hz, {bool highest = false}) async {}
  @override
  Future<bool> openSettings() async => false;
}
