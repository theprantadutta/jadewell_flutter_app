import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_activity.dart';
import 'package:jadewell_flutter_app/ui/widgets/ad_tap_guard.dart';

void main() {
  late AdActivity activity;
  late int taps;

  setUp(() {
    activity = AdActivity();
    taps = 0;
  });

  Future<void> pump(WidgetTester tester, {bool board = false}) => tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: AdTapGuard(
            activity: activity,
            boardScreen: board,
            child: GestureDetector(
              onTap: () => taps++,
              child: const SizedBox.expand(child: ColoredBox(color: Color(0xFF000000))),
            ),
          ),
        ),
      );

  Future<void> tap(WidgetTester tester) async {
    await tester.tapAt(const Offset(100, 100));
    await tester.pump();
  }

  testWidgets('taps pass when no ad is due', (tester) async {
    await pump(tester);
    activity.pending(); // decided but not yet imminent
    await tester.pump();
    await tap(tester);
    expect(taps, 1);
  });

  testWidgets('held while an ad is imminent or showing, and for 700 ms after it closes', (tester) async {
    await pump(tester);
    activity.imminent();
    await tester.pump();
    await tap(tester);
    activity.showing();
    await tester.pump();
    await tap(tester);
    expect(taps, 0);
    activity.dismissed();
    await tester.pump(const Duration(milliseconds: 650));
    await tap(tester);
    expect(taps, 0);
    await tester.pump(const Duration(milliseconds: 60));
    await tap(tester);
    expect(taps, 1);
  });

  testWidgets('a rewarded video closing (no imminent phase) also starts the window', (tester) async {
    await pump(tester);
    activity
      ..showing()
      ..dismissed();
    await tester.pump();
    await tap(tester);
    expect(taps, 0);
    await tester.pump(kAdTapGuard);
    await tap(tester);
    expect(taps, 1);
  });

  testWidgets('an ad that never showed releases at once', (tester) async {
    await pump(tester);
    activity.imminent();
    await tester.pump();
    activity.cancelled();
    await tester.pump();
    await tap(tester);
    expect(taps, 1);
  });

  testWidgets('an imminent ad that never comes stops holding after 3 s', (tester) async {
    await pump(tester);
    activity.imminent();
    await tester.pump(const Duration(seconds: 2));
    await tap(tester);
    expect(taps, 0);
    await tester.pump(const Duration(seconds: 1));
    await tap(tester);
    expect(taps, 1);
  });

  testWidgets('mounting during an imminent ad holds from the first frame', (tester) async {
    activity.imminent();
    await pump(tester);
    await tap(tester);
    expect(taps, 0);
    activity.cancelled();
  });

  testWidgets('a board screen reports itself while mounted', (tester) async {
    await pump(tester, board: true);
    expect(activity.boardOnScreen, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(activity.boardOnScreen, isFalse);
  });
}
