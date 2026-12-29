import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/ui/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Shared layout checks for the restyled screens.
///
/// [layoutSizes]: the phone frame of the reference screens (390 × 844) and
/// the canvas the Galaxy Tab A9 lays out on (601 × 1007, `JwTabletScale`).
const layoutSizes = {'narrow': Size(360, 780), 'phone': Size(390, 844), 'tablet': tabletSize};

/// OS text scales every screen must survive without overflowing.
const textScales = [1.0, 1.3];

/// The translations every screen is also checked in, on top of English:
/// at the narrow phone and the tablet, both text scales and both themes.
const translatedLocales = [
  Locale('pt'), Locale('es'), Locale('ar'), Locale('tr'), Locale('de'), Locale('fr'), Locale('it'), //
  Locale('id'), Locale('ru'), Locale('pl'), Locale('ja'), Locale('ko'), Locale('bn'), Locale('hi'),
];
const localeSizes = {'narrow': Size(360, 780), 'tablet': tabletSize};

/// Read by both screen harnesses: the app's locale and, when set, the theme
/// brightness that wins over the one a test passes. Set through [applyCase].
Locale? harnessLocale;
Brightness? harnessBrightness;

/// One overflow check: English at [layoutSizes] (named as before), then
/// every [translatedLocales] entry at [localeSizes].
typedef OverflowCase = ({String tag, Locale locale, Size size, double scale, Brightness? brightness});

/// English at [english] sizes, then the translations at [localeSizes] ×
/// [textScales] × both themes ([themes] false: one run, for tests that
/// loop the themes themselves).
Iterable<OverflowCase> overflowCases({Map<String, Size> english = layoutSizes, bool themes = true}) sync* {
  for (final size in english.entries) {
    for (final scale in textScales) {
      yield (
        tag: '${size.key} · text ${scale}x',
        locale: const Locale('en'),
        size: size.value,
        scale: scale,
        brightness: null,
      );
    }
  }
  for (final locale in translatedLocales) {
    for (final size in localeSizes.entries) {
      for (final scale in textScales) {
        for (final b in themes ? Brightness.values : const <Brightness?>[null]) {
          yield (
            tag: '${locale.languageCode} · ${size.key} · text ${scale}x${b == null ? '' : ' · ${b.name}'}',
            locale: locale,
            size: size.value,
            scale: scale,
            brightness: b,
          );
        }
      }
    }
  }
}

/// Applies [c]'s text scale, locale and theme for the rest of the test.
void applyCase(WidgetTester tester, OverflowCase c) {
  setTextScale(tester, c.scale);
  harnessLocale = c.locale;
  harnessBrightness = c.brightness;
  addTearDown(() {
    harnessLocale = null;
    harnessBrightness = null;
  });
}

/// The strings of [c]'s locale.
AppLocalizations caseL10n(OverflowCase c) => lookupAppLocalizations(c.locale);

/// Sets the OS text scale for the rest of the test.
void setTextScale(WidgetTester tester, double scale) {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Scrolls every vertical scrollable to its end (so lazily built content is
/// laid out) and fails on any exception, e.g. a RenderFlex overflow.
Future<void> expectNoOverflow(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  final lists = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
  for (var i = 0; i < lists.evaluate().length; i++) {
    for (var k = 0; k < 10; k++) {
      final f = lists.at(i);
      if (f.evaluate().isEmpty || !f.hitTestable().evaluate().isNotEmpty) break;
      await tester.drag(f, const Offset(0, -500), warnIfMissed: false);
      await tester.pumpAndSettle();
    }
  }
  expect(tester.takeException(), isNull);
}

/// Unmounts the app so the next pump builds a fresh ProviderScope (a
/// re-pump at the same spot would keep the old overrides and state).
Future<void> resetApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

/// Screenshots are opt-in: `JW_SHOTS=1 flutter test <file> --update-goldens`.
final bool shotsEnabled = Platform.environment.containsKey('JW_SHOTS');

/// `JW_SHOTS=tablet` takes them at the Tab A9's size, as `tablet_<name>`.
final bool tabletShots = Platform.environment['JW_SHOTS'] == 'tablet';

/// `JwTabletScale.canvasFor` the Galaxy Tab A9 (601 × 1007).
const tabletSize = Size(509, 853);

/// Writes the app to `build/phone_shots/<name>.png` (outside tracked files)
/// when [shotsEnabled], after loading every image for real. [depth] is how
/// many folders the calling test file sits below the package root; pass
/// [settle] false while something loops.
Future<void> maybeShot(WidgetTester tester, String name, {int depth = 3, bool settle = true}) async {
  if (!shotsEnabled) return;
  if (tabletShots) {
    final dpr = tester.view.devicePixelRatio;
    tester.view.physicalSize = tabletSize * dpr;
    // The Tab A9's status and gesture bars.
    tester.view.padding = FakeViewPadding(top: 21 * dpr, bottom: 13 * dpr);
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(tabletSize);
    await tester.pump();
  }
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  // A looping animation (the skeleton sweep) never settles.
  settle ? await tester.pumpAndSettle() : await tester.pump(const Duration(milliseconds: 100));
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('${'../' * depth}build/phone_shots/${tabletShots ? 'tablet_' : ''}$name.png'),
  );
}
