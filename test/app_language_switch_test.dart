import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/app.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart' show sharedPreferencesProvider;
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/ui/theme/jw_theme.dart';
import 'package:jadewell_flutter_app/ui/widgets/ad_tap_guard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('switching to a joined script and back keeps the app, instead of rebuilding it from scratch', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(MemorySettingsRepository()),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const JadewellApp(),
      ),
    );
    await tester.pump();
    Element app() => tester.element(find.byType(AdTapGuard).first);
    double? spacing() => Theme.of(app()).textTheme.labelSmall?.letterSpacing;
    final before = app();
    final container = ProviderScope.containerOf(before, listen: false);

    for (final language in ['ar', 'ru', 'bn', 'hi', 'en']) {
      await container.read(settingsProvider.notifier).change((s) => s.copyWith(language: () => language));
      await tester.pump(const Duration(milliseconds: 300));
      expect(Localizations.localeOf(app()).languageCode, language);
      expect(app(), same(before), reason: 'the app was rebuilt for $language');
      if (JwTheme.isCursive(Locale(language))) expect(spacing() ?? 0, 0);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
