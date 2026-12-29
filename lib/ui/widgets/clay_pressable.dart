import 'package:flutter/widgets.dart';

import '../theme/clay.dart';
import '../theme/jw_theme.dart';
import '../theme/jw_tokens.dart';
import 'reduce_motion.dart';

/// Minimum hit target (pt) for every interactive component.
const double kJwMinHitTarget = 48;

/// Shared press behaviour for every floating surface.
///
/// Motion: the surface dips to [pressedScale] first and quickest, driven by
/// the finger; a wash of ink follows it, and both settle back with a single
/// small overshoot (120 ms down, 280 ms up). Reduce motion: only the ink.
///
/// The hit area is at least [kJwMinHitTarget] in both axes (the layout grows,
/// the visual stays centred).
class ClayPressable extends StatefulWidget {
  const ClayPressable({
    super.key,
    required this.decoration,
    required this.child,
    this.onTap,
    this.onHaptic,
    this.semanticLabel,
    this.reduceMotion,
    this.pressedScale = 0.97,
    this.width,
    this.height,
    this.padding = EdgeInsets.zero,
    this.isButton = true,
    this.selected,
    this.dimWhenDisabled = true,
    this.held = false,
    this.inkColor,
  });

  final ClayDecoration decoration;
  final Widget child;
  final VoidCallback? onTap;

  /// Called on every successful tap, before [onTap].
  final VoidCallback? onHaptic;
  final String? semanticLabel;

  /// Explicit reduce-motion flag; null reads [JwReduceMotion].
  final bool? reduceMotion;
  final double pressedScale;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;
  final bool isButton;
  final bool? selected;

  /// Fade to 50% when [onTap] is null.
  final bool dimWhenDisabled;

  /// Hold the pressed pose (the Hint tool while a hint is showing).
  final bool held;

  /// The pressed wash; defaults to the theme's.
  final Color? inkColor;

  @override
  State<ClayPressable> createState() => _ClayPressableState();
}

class _ClayPressableState extends State<ClayPressable> with SingleTickerProviderStateMixin {
  // Unbounded so the release can overshoot slightly.
  late final AnimationController _press = AnimationController.unbounded(vsync: this, value: widget.held ? 1 : 0);
  TickerFuture? _downFuture;
  bool _reduce = false;

  bool get _enabled => widget.onTap != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = JwReduceMotion.of(context, widget.reduceMotion);
  }

  @override
  void didUpdateWidget(ClayPressable old) {
    super.didUpdateWidget(old);
    _reduce = JwReduceMotion.of(context, widget.reduceMotion);
    if (widget.held != old.held) widget.held ? _down() : _up();
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _down() {
    _downFuture = _press.animateTo(1, duration: JwMotion.instant, curve: _reduce ? JwMotion.linear : JwMotion.standard);
  }

  void _up() {
    void release() {
      if (!mounted || widget.held) return;
      _press.animateTo(
        0,
        duration: _reduce ? JwMotion.instant : JwMotion.base,
        curve: _reduce ? JwMotion.linear : JwMotion.springSoft,
      );
    }

    // A quick tap still shows the whole press before it settles.
    final down = _downFuture;
    _downFuture = null;
    if (down != null && _press.isAnimating && _press.value < 1) {
      down.whenCompleteOrCancel(release);
    } else {
      release();
    }
  }

  void _tap() {
    widget.onHaptic?.call();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final ink = widget.inkColor ?? context.jw.pressed;
    final surface = AnimatedBuilder(
      animation: _press,
      child: DecoratedBox(
        decoration: widget.decoration,
        child: CustomPaint(
          painter: _InkPainter(_press, ink, widget.decoration.radius),
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: Padding(padding: widget.padding, child: widget.child),
          ),
        ),
      ),
      // Always a Transform, so the first press doesn't rebuild the child.
      builder: (context, child) =>
          Transform.scale(scale: _reduce ? 1 : 1 - (1 - widget.pressedScale) * _press.value, child: child),
    );
    return Semantics(
      container: true,
      button: widget.isButton,
      enabled: _enabled,
      selected: widget.selected,
      label: widget.semanticLabel,
      excludeSemantics: widget.semanticLabel != null,
      onTap: _enabled ? _tap : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _enabled ? (_) => _down() : null,
        onTapUp: _enabled ? (_) => _up() : null,
        onTapCancel: _enabled ? _up : null,
        onTap: _enabled ? _tap : null,
        excludeFromSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: kJwMinHitTarget, minHeight: kJwMinHitTarget),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            // Undo waking up after the first match eases in, not a flash.
            child: AnimatedOpacity(
              opacity: _enabled || !widget.dimWhenDisabled ? 1 : 0.45,
              duration: _reduce ? Duration.zero : JwMotion.quick,
              child: surface,
            ),
          ),
        ),
      ),
    );
  }
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.press, this.color, this.radius) : super(repaint: press);

  final Animation<double> press;
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final t = press.value.clamp(0.0, 1.0);
    if (t == 0) return;
    final r = radius.clamp(0.0, size.shortestSide / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(r)),
      Paint()..color = color.withValues(alpha: color.a * t),
    );
  }

  @override
  bool shouldRepaint(_InkPainter old) => old.press != press || old.color != color || old.radius != radius;
}
