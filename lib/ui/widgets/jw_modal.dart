import 'package:material_ui/material_ui.dart';

import '../theme/jw_theme.dart';
import '../theme/jw_tokens.dart';
import 'jw_buttons.dart';
import 'jw_containers.dart';
import 'reduce_motion.dart';

/// Shows a dialog over the current screen.
///
/// Motion: the scrim leads and quiets the page (first 180 ms); the card then
/// rises 28 pt and fades in, driven by one 320 ms controller; it ends still,
/// with no overshoot. Closing is quicker (200 ms). Reduce motion: a 150 ms
/// fade.
///
/// The card stays centred, keeps phone proportions on tablets, scrolls when
/// the text is large and moves above the keyboard.
Future<T?> showJwModal<T>(BuildContext context, {required WidgetBuilder builder, bool dismissible = true}) =>
    Navigator.of(context, rootNavigator: true).push(
      _JwModalRoute<T>(
        builder: builder,
        dismissible: dismissible,
        label: MaterialLocalizations.of(context).modalBarrierDismissLabel,
        reduce: JwReduceMotion.of(context),
      ),
    );

class _JwModalRoute<T> extends PopupRoute<T> {
  _JwModalRoute({required this.builder, required this.dismissible, required this.label, required this.reduce});

  final WidgetBuilder builder;
  final bool dismissible;
  final String label;
  final bool reduce;

  @override
  bool get barrierDismissible => dismissible;

  @override
  String? get barrierLabel => label;

  @override
  Color? get barrierColor => null;

  @override
  Duration get transitionDuration => Duration(milliseconds: reduce ? 150 : 320);

  @override
  Duration get reverseTransitionDuration => Duration(milliseconds: reduce ? 150 : 200);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    // The theme is read here, not when pushed, so an open dialog follows a
    // light/dark switch.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kJwCardMaxWidth + 42),
              child: Material(
                type: MaterialType.transparency,
                child: DefaultTextStyle(
                  style: context.jw.text.body,
                  child: Builder(builder: builder),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final scrim = context.jw.scrim;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final v = animation.value;
        final closing = animation.status == AnimationStatus.reverse;
        double dim = v, show = v, rise = 0;
        if (!reduce) {
          if (closing) {
            rise = 14 * JwMotion.exit.transform(1 - v);
          } else {
            dim = JwMotion.standard.transform((v / 0.56).clamp(0.0, 1.0));
            final card = Curves.easeOutCubic.transform(((v - 0.12) / 0.88).clamp(0.0, 1.0));
            show = card;
            rise = 28 * (1 - card);
          }
        }
        return Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(color: scrim.withValues(alpha: scrim.a * dim)),
              ),
            ),
            Positioned.fill(
              child: Opacity(
                opacity: show.clamp(0.0, 1.0),
                child: Transform.translate(offset: Offset(0, rise), child: child),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Yes/no confirmation; resolves true only when [confirmLabel] is tapped.
Future<bool> showJwConfirm(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = false,
  Widget? leading,
}) async {
  final result = await showJwModal<bool>(
    context,
    builder: (ctx) => JwDialog(
      leading: leading,
      title: title,
      body: body,
      actions: [
        JwButton.primary(
          label: confirmLabel,
          danger: destructive,
          expand: true,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
        JwButton.tertiary(label: cancelLabel, expand: true, onPressed: () => Navigator.of(ctx).pop(false)),
      ],
    ),
  );
  return result ?? false;
}
