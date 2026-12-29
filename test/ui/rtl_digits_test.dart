import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/ui/l10n/locale_text.dart';
import 'package:jadewell_flutter_app/ui/widgets/odometer_text.dart';

void main() {
  test('latinDigits maps Arabic, Bengali and Devanagari digits', () {
    expect(latinDigits('الثلاثاء ١٥ ديسمبر'), 'الثلاثاء 15 ديسمبر');
    expect(latinDigits('۱۲۳'), '123');
    expect(latinDigits('১২,৩৪৫ · ३१'), '12,345 · 31'); // Bengali, Devanagari
    expect(latinDigits('1:05'), '1:05');
  });

  for (final reduce in [false, true]) {
    testWidgets('OdometerText keeps digit order in RTL (reduce motion: $reduce)', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.rtl,
          child: Center(
            child: OdometerText('0:05', style: const TextStyle(fontSize: 20), reduceMotion: reduce),
          ),
        ),
      );
      if (reduce) {
        final text = tester.widget<Text>(find.text('0:05'));
        expect(text.textDirection, TextDirection.ltr);
      } else {
        // Each character is its own widget: left-to-right positions must
        // spell "0:05", not the mirrored "50:0".
        final chars = ['0', ':', '0', '5'];
        final xs = <double>[];
        final zeros = find.text('0').evaluate().map((e) => tester.getTopLeft(find.byWidget(e.widget).first).dx).toList()
          ..sort();
        xs
          ..add(zeros[0])
          ..add(tester.getTopLeft(find.text(':')).dx)
          ..add(zeros[1])
          ..add(tester.getTopLeft(find.text('5')).dx);
        expect(chars.length, xs.length);
        for (var i = 1; i < xs.length; i++) {
          expect(xs[i], greaterThan(xs[i - 1]), reason: 'character $i out of order');
        }
        expect(tester.getTopLeft(find.text('5')).dx, greaterThan(tester.getTopLeft(find.text(':')).dx));
      }
    });
  }
}
