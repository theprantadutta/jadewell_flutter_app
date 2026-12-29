import 'dart:async';

import '../../data/models/settings.dart';
import '../../data/repositories/repositories.dart';

/// Demo mode's settings: starts from the saved ones (so start-up costs what
/// it really costs), skips the first-run board, and keeps every change in
/// memory so the demo never alters the player's settings.
class DemoSettingsRepository implements SettingsRepository {
  DemoSettingsRepository(this._saved);

  final SettingsRepository _saved;
  final _changes = StreamController<AppSettings>.broadcast();
  AppSettings? _value;

  @override
  Future<AppSettings> read() async => _value ??= (await _saved.read()).copyWith(onboardingDone: true);

  @override
  Stream<AppSettings> watch() async* {
    yield await read();
    yield* _changes.stream;
  }

  @override
  Future<void> write(AppSettings settings) async {
    _value = settings;
    _changes.add(settings);
  }
}
