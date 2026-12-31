import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/ui/theme/jw_theme.dart';
import 'package:jadewell_flutter_app/ui/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../golden_helpers.dart' show loadJwFonts;

void main() {
  setUpAll(loadJwFonts);

  Future<void> pump(WidgetTester tester, String title, String value, {double scale = 1}) => tester.pumpWidget(
    MaterialApp(
      theme: buildJwThemeData(Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: Center(
            // The row on a 360 dp phone.
            child: SizedBox(
              width: 316,
              child: JwListRow(icon: JwIcons.user, title: title, value: value, chevron: true),
            ),
          ),
        ),
      ),
    ),
  );

  for (final scale in [1.0, 1.3]) {
    for (final (title, value) in [
      ('Account', 'a.very.long.address@example.com'),
      ('Actualizaciones', 'Actualización disponible'),
    ]) {
      testWidgets('"$title" keeps its word whole next to a long value (text ×$scale)', (tester) async {
        await pump(tester, title, value, scale: scale);
        expect(tester.takeException(), isNull);
        final t = find.text(title);
        final style = tester.widget<Text>(t).style!;
        // One line: less than two lines tall.
        expect(tester.getSize(t).height, lessThan(style.fontSize! * scale * 2));
        expect(tester.getSize(find.text(value)).width, greaterThanOrEqualTo(48));
      });
    }
  }

  testWidgets('a short value still sits at the edge', (tester) async {
    await pump(tester, 'Tile size', 'Large');
    final chevron = find.byWidgetPredicate((w) => w is JwIcon && w.size == 17);
    expect(tester.getTopLeft(chevron).dx - tester.getTopRight(find.text('Large')).dx, closeTo(8, 0.5));
  });
}
