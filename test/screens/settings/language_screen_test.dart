import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/settings.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/ui/l10n/app_languages.dart';
import 'package:jadewell_flutter_app/ui/l10n/generated/app_localizations.dart';
import 'package:jadewell_flutter_app/ui/screens/settings/language_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../meta_checks.dart';
import 'harness.dart';

void main() {
  test('unsupported device languages fall back to English, not to the first alphabetically', () {
    expect(AppLocalizations.supportedLocales.first, const Locale('en'));
    expect(resolveAppLocale(null, const [Locale('sv', 'SE')]), const Locale('en'));
    expect(resolveAppLocale(null, const [Locale('sv'), Locale('de', 'DE')]), const Locale('de'));
    expect(resolveAppLocale(null, const [Locale('bn', 'BD')]), const Locale('bn'));
  });

  test('a chosen language wins; an unknown code follows the device', () {
    expect(resolveAppLocale('ja', const [Locale('de')]), const Locale('ja'));
    expect(resolveAppLocale('xx', const [Locale('de')]), const Locale('de'));
    expect(chosenLocale(null), isNull);
  });

  test('there are 15 languages', () => expect(appLanguages, hasLength(15)));

  setUpAll(loadJwFonts);

  late MemorySettingsRepository repo;
  late RecordingAnalytics analytics;

  Future<void> pump(WidgetTester tester, {Size size = const Size(390, 844), Brightness? brightness}) async {
    repo = MemorySettingsRepository();
    analytics = RecordingAnalytics();
    await pumpScreen(
      tester,
      const LanguageScreen(),
      size: size,
      brightness: brightness ?? Brightness.light,
      overrides: [settingsRepositoryProvider.overrideWithValue(repo), analyticsProvider.overrideWithValue(analytics)],
    );
    await tester.pumpAndSettle();
  }

  Finder row(String code) => find.byKey(ValueKey('language-$code'));
  bool checked(WidgetTester tester, String code) => tester
      .widget<Semantics>(find.ancestor(of: row(code), matching: find.byType(Semantics)).first)
      .properties
      .selected!;

  testWidgets('picking a language saves it, moves the check and logs the code; the device row undoes it', (
    tester,
  ) async {
    await pump(tester);
    expect(checked(tester, 'system'), isTrue);

    await tester.scrollUntilVisible(row('bn'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(row('bn'));
    await tester.pumpAndSettle();
    expect((await repo.read()).language, 'bn');
    expect(checked(tester, 'bn'), isTrue);
    expect(checked(tester, 'system'), isFalse);
    expect(analytics.events.last.$1, 'settings_changed');
    expect(analytics.events.last.$2, {'setting': 'language', 'setting_value': 'bn'});

    await tester.scrollUntilVisible(row('system'), -200, scrollable: find.byType(Scrollable).first);
    await tester.tap(row('system'));
    await tester.pumpAndSettle();
    expect((await repo.read()).language, isNull);
    expect(analytics.events.last.$2, {'setting': 'language', 'setting_value': 'system'});
  });

  test('other settings survive a language change', () {
    const s = AppSettings(theme: ThemePreference.dark, language: 'fr');
    expect(s.copyWith(music: false).language, 'fr');
    expect(s.copyWith(language: () => null).theme, ThemePreference.dark);
  });

  for (final c in overflowCases()) {
    testWidgets('language layout · ${c.tag}: no overflow', (tester) async {
      applyCase(tester, c);
      await pump(tester, size: c.size, brightness: c.brightness);
      await expectNoOverflow(tester);
    });
  }

  for (final b in Brightness.values) {
    testWidgets('language shots ${b.name}', skip: !shotsEnabled, (tester) async {
      await pump(tester, brightness: b);
      await maybeShot(tester, 'language_${b.name}');
    });
  }
}
