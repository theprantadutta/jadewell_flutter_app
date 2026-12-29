import 'dart:async';

import 'package:flutter/widgets.dart';

import '../art/svg_path.dart';
import '../theme/jw_tokens.dart';
import 'reduce_motion.dart';

/// Press feedback for bare text and small icons (links, "All layouts").
///
/// Motion: the content dims at once under the finger, driven by the press,
/// and eases back on release (180 ms). Reduce motion: the same; nothing moves.
class JwPressFade extends StatefulWidget {
  const JwPressFade({super.key, required this.onTap, required this.child});

  final VoidCallback? onTap;
  final Widget child;

  @override
  State<JwPressFade> createState() => _JwPressFadeState();
}

class _JwPressFadeState extends State<JwPressFade> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: on ? (_) => _set(true) : null,
      onTapUp: on ? (_) => _set(false) : null,
      onTapCancel: on ? () => _set(false) : null,
      onTap: widget.onTap,
      child: AnimatedOpacity(
        opacity: _down ? 0.5 : 1,
        duration: _down ? const Duration(milliseconds: 40) : JwMotion.quick,
        child: widget.child,
      ),
    );
  }
}

/// Follows its child's height, so what sits below glides instead of jumping
/// (a row leaving a list, an error line under a field).
///
/// Motion: the edge moves after the content changed (280 ms, slowing into
/// place). Reduce motion: the new height at once.
class JwResize extends StatelessWidget {
  const JwResize({super.key, required this.child, this.duration = JwMotion.base});

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) => JwReduceMotion.of(context)
      ? child
      : AnimatedSize(duration: duration, curve: JwMotion.easeOutSoft, alignment: Alignment.topCenter, child: child);
}

/// Shows [child] when there is one and folds away when it becomes null.
///
/// Motion: room opens first and the content fades in behind it (280 ms);
/// leaving, it fades as the room closes. Reduce motion: a 150 ms fade.
class JwReveal extends StatelessWidget {
  const JwReveal({super.key, required this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final reduce = JwReduceMotion.of(context);
    return AnimatedSwitcher(
      duration: reduce ? const Duration(milliseconds: 150) : JwMotion.base,
      layoutBuilder: (current, previous) =>
          Stack(alignment: Alignment.topCenter, fit: StackFit.passthrough, children: [...previous, ?current]),
      transitionBuilder: (child, animation) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (_, c) {
          final t = animation.value;
          return ClipRect(
            // Open: no clip, so the panel's shadow shows.
            clipBehavior: t == 1 ? Clip.none : Clip.hardEdge,
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: reduce ? 1 : JwMotion.standard.transform(t),
              child: Opacity(opacity: reduce ? t : ((t - 0.3) / 0.7).clamp(0.0, 1.0), child: c),
            ),
          );
        },
      ),
      child: child == null
          ? const SizedBox(key: ValueKey('none'), width: double.infinity)
          : SizedBox(key: const ValueKey('some'), width: double.infinity, child: child),
    );
  }
}

/// Swells [child] once when [on] turns true: something was won or finished.
///
/// Motion: the whole surface leads, driven by the change; up to 1.06 and back
/// to rest (360 ms). Reduce motion: nothing moves.
class JwPulse extends StatefulWidget {
  const JwPulse({super.key, required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  State<JwPulse> createState() => _JwPulseState();
}

class _JwPulseState extends State<JwPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: JwMotion.gentle, value: 1);
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.06).chain(CurveTween(curve: Curves.easeOut)), weight: 35),
    TweenSequenceItem(tween: Tween(begin: 1.06, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 65),
  ]).animate(_c);

  @override
  void didUpdateWidget(JwPulse old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on && !JwReduceMotion.of(context)) unawaited(_c.forward(from: 0));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(scale: _scale, child: widget.child);
}

/// The check icon, drawn stroke first.
///
/// Motion: the stroke runs from its short end to its long one when [on] turns
/// true and ends as the plain check icon (280 ms); it fades when [on] turns
/// false. A check that is already on is simply there. Reduce motion: a cut.
class JwDrawnCheck extends StatelessWidget {
  const JwDrawnCheck({super.key, required this.on, required this.size, required this.color});

  final bool on;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: on ? 1 : 0),
    duration: JwReduceMotion.of(context) ? Duration.zero : JwMotion.base,
    curve: JwMotion.standard,
    builder: (context, t, _) => CustomPaint(
      size: Size.square(size),
      painter: _CheckPainter(t, color, drawing: on),
    ),
  );
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.t, this.color, {required this.drawing});

  final double t;
  final Color color;
  final bool drawing;

  static final Path _path = koiPath('M4 12L9 17 20 6');

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    final paint = Paint()
      ..color = drawing ? color : color.withValues(alpha: color.a * t)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..save()
      ..scale(size.shortestSide / 24);
    if (!drawing || t >= 1) {
      canvas.drawPath(_path, paint);
    } else {
      for (final m in _path.computeMetrics()) {
        canvas.drawPath(m.extractPath(0, m.length * t), paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.t != t || old.color != color || old.drawing != drawing;
}
