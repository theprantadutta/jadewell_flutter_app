import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/settings.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/ui/demo/demo_settings.dart';

void main() {
  test('demo settings start from the saved ones and never write back', () async {
    final saved = MemorySettingsRepository(const AppSettings(music: false, theme: ThemePreference.light));
    final demo = DemoSettingsRepository(saved);

    final start = await demo.read();
    expect(start.music, isFalse);
    expect(start.onboardingDone, isTrue, reason: 'the demo skips the first-run board');

    final seen = <ThemePreference>[];
    final sub = demo.watch().listen((s) => seen.add(s.theme));
    await pumpEventQueue();
    await demo.write(start.copyWith(theme: ThemePreference.dark));
    await pumpEventQueue();
    await sub.cancel();

    expect(seen, [ThemePreference.light, ThemePreference.dark]);
    expect((await demo.read()).theme, ThemePreference.dark);
    expect((await saved.read()).theme, ThemePreference.light);
    expect((await saved.read()).onboardingDone, isFalse);
  });
}
