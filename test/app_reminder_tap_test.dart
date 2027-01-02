import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jadewell_flutter_app/app.dart';

void main() {
  testWidgets('a reminder tap opens Daily only while Home is the top screen', (tester) async {
    final router = GoRouter(
      initialLocation: '/home?view=collection',
      routes: [
        for (final p in ['/home', '/daily', '/game/:layoutId']) GoRoute(path: p, builder: (_, _) => const SizedBox()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Router.withConfig(config: router),
      ),
    );
    await tester.pumpAndSettle();
    bool onTop() => isHomeOnTop(router.routerDelegate.currentConfiguration);
    expect(onTop(), isTrue);

    for (final over in ['/game/turtle', '/daily']) {
      unawaited(router.push(over));
      await tester.pumpAndSettle();
      expect(onTop(), isFalse, reason: '$over is over Home');
      router.pop();
      await tester.pumpAndSettle();
      expect(onTop(), isTrue);
    }

    router.go('/daily');
    await tester.pumpAndSettle();
    expect(onTop(), isFalse);
  });

  testWidgets('a push tap waits for Home, never leaves a board, and opens its screen elsewhere', (tester) async {
    final router = GoRouter(
      routes: [
        for (final p in [
          '/',
          '/how-to-play',
          '/home',
          '/settings',
          '/friends',
          '/daily/play',
          '/game/:id',
          '/cleared/:id',
        ])
          GoRoute(path: p, builder: (_, _) => const SizedBox()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Router.withConfig(config: router),
      ),
    );
    const wait = PushTapAction.wait, drop = PushTapAction.drop, open = PushTapAction.open;
    for (final (at, expected) in [
      ('/', wait),
      ('/how-to-play?board=sprout', wait),
      ('/home', open),
      ('/settings', open),
      ('/friends', drop), // there already
      ('/daily/play', drop),
      ('/game/turtle', drop),
      ('/cleared/turtle', drop),
    ]) {
      router.go(at);
      await tester.pumpAndSettle();
      expect(pushTapAction(router.routerDelegate.currentConfiguration, '/friends'), expected, reason: at);
    }
  });
}
