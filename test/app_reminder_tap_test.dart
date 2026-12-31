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
}
