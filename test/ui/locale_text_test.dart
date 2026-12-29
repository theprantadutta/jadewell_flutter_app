import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/ui/l10n/locale_text.dart';

void main() {
  testWidgets('a handle keeps its @ in front in Arabic', (tester) async {
    late String rtl, ltr;
    for (final d in TextDirection.values) {
      await tester.pumpWidget(
        Directionality(
          textDirection: d,
          child: Builder(
            builder: (context) {
              d == TextDirection.rtl ? rtl = handleFor(context, 'mira') : ltr = handleFor(context, 'mira');
              return const SizedBox();
            },
          ),
        ),
      );
    }
    expect(ltr, '@mira');
    expect(rtl, '\u2066@mira\u2069');
  });
}
