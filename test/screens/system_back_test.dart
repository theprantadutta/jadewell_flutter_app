import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jadewell_flutter_app/ui/router.dart';
import 'package:jadewell_flutter_app/ui/screens/settings/screen_chrome.dart';
import 'package:material_ui/material_ui.dart';

import 'home/screen_harness.dart';

/// The phone's own Back button must never close the app from inside a page.
void main() {
  Future<void> pump(WidgetTester tester) => pumpScreen(
    tester,
    initial: AppRoutes.leaderboard,
    overrides: const [],
    screens: {
      AppRoutes.leaderboard: (context) => JwPage(
        title: 'Leaderboard',
        child: TextButton(onPressed: () => context.push(AppRoutes.friends), child: const Text('open friends')),
      ),
      AppRoutes.friends: (_) => const JwPage(title: 'Friends', child: SizedBox()),
    },
  );

  testWidgets('a page opened in place of another goes to Home on system Back', (tester) async {
    await pump(tester);
    await tester.pumpAndSettle();
    expect(await tester.binding.handlePopRoute(), isTrue, reason: 'false closes the app');
    await tester.pumpAndSettle();
    expect(find.text('route:${AppRoutes.home}'), findsOneWidget);
  });

  testWidgets('also after another page was opened on it and closed', (tester) async {
    await pump(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('open friends'));
    await tester.pumpAndSettle();
    // The covered page builds again meanwhile (theme, language, new data).
    tester.platformDispatcher.textScaleFactorTestValue = 1.1;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('open friends'), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue, reason: 'false closes the app');
    await tester.pumpAndSettle();
    expect(find.text('route:${AppRoutes.home}'), findsOneWidget);
  });

  test('every screen in the router handles system Back', () {
    final router = File('lib/ui/router.dart').readAsStringSync();
    final screens = {for (final m in RegExp(r'(?:const |=> )(\w+Screen)\(').allMatches(router)) m[1]!}
      ..removeAll({'SplashScreen', 'DevGalleryScreen'});
    expect(screens.length, greaterThan(12));
    final sources = [
      for (final f in Directory('lib/ui/screens').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart')) f.readAsStringSync(),
    ];
    for (final s in screens) {
      final file = sources.singleWhere((t) => t.contains('class $s '));
      expect(file, matches(RegExp(r'JwPage\(|PopScope\(')), reason: s);
    }
  });
}
