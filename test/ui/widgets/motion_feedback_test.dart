import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/ui/theme/jw_theme.dart';
import 'package:jadewell_flutter_app/ui/widgets/skeleton/jw_skeleton.dart';
import 'package:jadewell_flutter_app/ui/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child, {bool reduce = false}) => MaterialApp(
  theme: buildJwThemeData(Brightness.light)
      .copyWith(platform: TargetPlatform.android, pageTransitionsTheme: JwPageTransitionsBuilder.theme),
  builder: (_, c) => JwReduceMotion(enabled: reduce, child: c!),
  home: Scaffold(
    body: Align(alignment: Alignment.topLeft, child: child),
  ),
);

void main() {
  for (final reduce in [false, true]) {
    testWidgets(
      'pages open with the app reduce-motion setting ${reduce ? 'on: a still fade' : 'off: the system way'}',
      (tester) async {
        await tester.pumpWidget(_app(const Text('one'), reduce: reduce));
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('two'))))
            .ignore();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        final base = find.byWidgetPredicate((w) => '${w.runtimeType}'.contains('PredictiveBack'));
        expect(base, reduce ? findsNothing : findsWidgets);
        if (reduce) {
          expect(tester.getTopLeft(find.text('two')), Offset.zero);
          expect(tester.getTopLeft(find.text('one')), Offset.zero);
        }
        await tester.pumpAndSettle();
        expect(find.text('two'), findsOneWidget);
      },
    );
  }

  testWidgets('JwReveal opens room, then folds away and leaves nothing behind', (tester) async {
    Widget at({required bool shown}) => _app(
      SizedBox(
        width: 200,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            JwReveal(child: shown ? const SizedBox(height: 100, child: Text('offer')) : null),
            const Text('below'),
          ],
        ),
      ),
    );
    double below() => tester.getTopLeft(find.text('below')).dy;
    await tester.pumpWidget(at(shown: false));
    expect(below(), 0);
    await tester.pumpWidget(at(shown: true));
    await tester.pump(const Duration(milliseconds: 140));
    expect(below(), allOf(greaterThan(0), lessThan(100)));
    await tester.pumpAndSettle();
    expect(below(), 100);
    await tester.pumpWidget(at(shown: false));
    await tester.pump(const Duration(milliseconds: 140));
    expect(below(), allOf(greaterThan(0), lessThan(100)));
    await tester.pumpAndSettle();
    expect(below(), 0);
    expect(find.text('offer'), findsNothing);
  });

  testWidgets('JwPulse swells once and comes to rest; reduced motion keeps it still', (tester) async {
    double scale() => tester
        .widget<ScaleTransition>(find.descendant(of: find.byType(JwPulse), matching: find.byType(ScaleTransition)))
        .scale
        .value;
    for (final reduce in [false, true]) {
      await tester.pumpWidget(_app(const JwPulse(on: false, child: Text('card')), reduce: reduce));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_app(const JwPulse(on: true, child: Text('card')), reduce: reduce));
      await tester.pump(const Duration(milliseconds: 120));
      expect(scale(), reduce ? 1 : greaterThan(1.02));
      await tester.pumpAndSettle();
      expect(scale(), 1);
    }
  });

  testWidgets('a done button keeps its width and stops animating', (tester) async {
    Widget at({required bool done}) =>
        _app(JwButton.secondary(label: 'Copy', small: true, done: done, onPressed: () {}));
    await tester.pumpWidget(at(done: false));
    final width = tester.getSize(find.byType(ClayPressable)).width;
    await tester.pumpWidget(at(done: true));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ClayPressable)).width, width);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the skeleton fades out under the content and is gone afterwards', (tester) async {
    Widget at({required bool loading}) => _app(
      SizedBox(
        height: 300,
        child: JwSkeletonSwitcher(
          loading: loading,
          skeleton: const JwSkeletonPage(),
          builder: (_) => const Text('content'),
        ),
      ),
    );
    await tester.pumpWidget(at(loading: true));
    await tester.pump(const Duration(milliseconds: 130));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(JwSkeletonPage), findsOneWidget);
    await tester.pumpWidget(at(loading: false));
    // How long the skeleton is still held depends on the wall clock.
    for (var i = 0; i < 40 && find.text('content').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.text('content'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(JwSkeletonPage), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.byType(JwSkeletonPage), findsNothing);
  });
}
