import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/state/cross_promo_providers.dart';
import 'package:jadewell_flutter_app/ui/screens/developer/developer_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../meta_checks.dart';
import '../settings/harness.dart';

void main() {
  setUpAll(loadJwFonts);
  late List<Uri> launched;
  late bool opens;
  setUp(() {
    launched = [];
    opens = true;
  });

  Future<void> pump(WidgetTester tester, {Size size = const Size(390, 844), Brightness brightness = Brightness.light}) =>
      pumpScreen(
        tester,
        const DeveloperScreen(version: '2.0.0 (12)'),
        size: size,
        brightness: brightness,
        overrides: [
          storePlatformProvider.overrideWithValue(TargetPlatform.android),
          externalUrlOpenerProvider.overrideWithValue((uri) async {
            launched.add(uri);
            return opens;
          }),
        ],
      );

  testWidgets('says who makes the game and opens the website', (tester) async {
    await pump(tester);
    await tester.pumpAndSettle();
    expect(find.text('Meet the developer'), findsOneWidget);
    expect(find.text('Pranta Dutta'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('developer-website')));
    await tester.pumpAndSettle();
    expect(launched, [DeveloperScreen.website]);
  });

  testWidgets('a website that cannot open says so', (tester) async {
    opens = false;
    await pump(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('developer-website')));
    await tester.pump();
    await tester.pump();
    expect(find.text("Couldn't open pranta.dev."), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('More games opens', (tester) async {
    await pump(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('developer-more-games')));
    await tester.pumpAndSettle();
    expect(find.textContaining('route:/more-games'), findsOneWidget);
  });

  for (final c in overflowCases()) {
    testWidgets('developer · ${c.tag}: no overflow', (tester) async {
      applyCase(tester, c);
      for (final b in c.brightness == null ? Brightness.values : [c.brightness!]) {
        await pump(tester, size: c.size, brightness: b);
        await tester.pumpAndSettle();
        await expectNoOverflow(tester);
        await resetApp(tester);
      }
    });
  }
  for (final b in Brightness.values) {
    testWidgets('developer shots ${b.name}', skip: !shotsEnabled, (tester) async {
      await pump(tester, brightness: b);
      await tester.pumpAndSettle();
      await maybeShot(tester, 'developer_${b.name}');
    });
  }
}
