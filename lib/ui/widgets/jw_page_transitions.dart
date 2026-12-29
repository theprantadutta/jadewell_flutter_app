import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'reduce_motion.dart';

/// The platform's page transition, or a plain fade when motion is reduced.
///
/// Motion: the system's own (Android's predictive back, the iOS slide), driven
/// by the push or the back gesture. Reduce motion, in the app's settings or
/// the system's: the new page fades in and the one below stays still.
class JwPageTransitionsBuilder extends PageTransitionsBuilder {
  const JwPageTransitionsBuilder(this.base);

  final PageTransitionsBuilder base;

  static const theme = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: JwPageTransitionsBuilder(PredictiveBackPageTransitionsBuilder()),
      TargetPlatform.iOS: JwPageTransitionsBuilder(CupertinoPageTransitionsBuilder()),
    },
  );

  @override
  Duration get transitionDuration => base.transitionDuration;

  @override
  Duration get reverseTransitionDuration => base.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition {
    final inner = base.delegatedTransition;
    if (inner == null) return null;
    return (context, animation, secondaryAnimation, allowSnapshotting, child) =>
        JwReduceMotion.of(context) ? child : inner(context, animation, secondaryAnimation, allowSnapshotting, child);
  }

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => JwReduceMotion.of(context)
      ? FadeTransition(opacity: animation, child: child)
      : base.buildTransitions<T>(route, context, animation, secondaryAnimation, child);
}
