import 'package:flutter/widgets.dart';

import '../l10n/generated/app_localizations.dart';
import '../theme/clay.dart';
import '../theme/jw_theme.dart';
import '../theme/jw_tokens.dart';
import 'clay_pressable.dart';
import 'reduce_motion.dart';

/// A thin progress track.
///
/// Motion: the fill leads, growing from the reading edge (600 ms, slowing
/// into place). Reduce motion: 150 ms.
class JwProgressTrack extends StatelessWidget {
  const JwProgressTrack({super.key, required this.value, this.height = 6, this.semanticLabel, this.reduceMotion});

  /// 0…1.
  final double value;
  final double height;
  final String? semanticLabel;
  final bool? reduceMotion;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final reduce = JwReduceMotion.of(context, reduceMotion);
    final v = value.clamp(0.0, 1.0);
    final rtl = Directionality.maybeOf(context) == TextDirection.rtl;
    return Semantics(
      label: semanticLabel,
      value: '${(v * 100).round()}%',
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: v),
        duration: reduce ? const Duration(milliseconds: 150) : JwMotion.slow,
        curve: reduce ? JwMotion.linear : JwMotion.easeOutSoft,
        builder: (context, t, _) => CustomPaint(
          size: Size(double.infinity, height),
          painter: _TrackPainter(t, jw.colors.track, jw.accent, rtl),
        ),
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(this.value, this.track, this.fill, this.rtl);

  final double value;
  final Color track, fill;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, r), Paint()..color = track);
    if (value <= 0) return;
    final w = (size.width * value).clamp(size.height, size.width);
    final rect = Rect.fromLTWH(rtl ? size.width - w : 0, 0, w, size.height);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, r), Paint()..color = fill);
  }

  @override
  bool shouldRepaint(_TrackPainter old) =>
      old.value != value || old.track != track || old.fill != fill || old.rtl != rtl;
}

/// [segments] short bars, the first [filled] in jade; a newly filled one
/// grows in from its start.
class JwSegmentedProgress extends StatelessWidget {
  const JwSegmentedProgress({
    super.key,
    required this.segments,
    required this.filled,
    this.semanticLabel,
    this.reduceMotion,
  });

  final int segments;
  final int filled;
  final String? semanticLabel;
  final bool? reduceMotion;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticLabel,
    value:
        Localizations.of<AppLocalizations>(context, AppLocalizations)?.semanticsProgress(filled, segments) ??
        '$filled of $segments',
    child: ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < segments; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: JwProgressTrack(value: i < filled ? 1 : 0, reduceMotion: reduceMotion),
            ),
          ],
        ],
      ),
    ),
  );
}

/// The on/off switch, 44 × 25.
///
/// Motion: the knob leads and stretches slightly towards where it is going;
/// the track's colour follows; it ends round and still (220 ms). Reduce
/// motion: a 120 ms change with no stretch.
class JwToggle extends StatelessWidget {
  const JwToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.onHaptic,
    this.semanticLabel,
    this.reduceMotion,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final VoidCallback? onHaptic;
  final String? semanticLabel;
  final bool? reduceMotion;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final reduce = JwReduceMotion.of(context, reduceMotion);
    final enabled = onChanged != null;
    final rtl = Directionality.maybeOf(context) == TextDirection.rtl;
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: semanticLabel,
      onTap: enabled ? _toggle : null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: enabled ? _toggle : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: kJwMinHitTarget, minHeight: kJwMinHitTarget),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Opacity(
              opacity: enabled ? 1 : 0.5,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: value ? 1 : 0),
                duration: reduce ? JwMotion.instant : const Duration(milliseconds: 220),
                curve: reduce ? JwMotion.linear : JwMotion.standard,
                builder: (context, t, _) => CustomPaint(
                  size: const Size(44, 25),
                  painter: _TogglePainter(t, jw, stretch: !reduce, rtl: rtl),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _toggle() {
    onHaptic?.call();
    onChanged?.call(!value);
  }
}

class _TogglePainter extends CustomPainter {
  _TogglePainter(this.t, this.jw, {required this.stretch, required this.rtl});

  final double t;
  final JwTheme jw;
  final bool stretch, rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final off = jw.colors.track.withValues(alpha: 0.44);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2)),
      Paint()..color = Color.lerp(off, jw.switchOn, t)!,
    );
    const d = 19.0;
    final extra = stretch ? 5 * 4 * t * (1 - t) : 0.0;
    var x = 3 + (size.width - 6 - d) * t - extra / 2;
    if (rtl) x = size.width - x - d - extra;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, 3, d + extra, d), const Radius.circular(d / 2)),
      Paint()..color = JwBase.white,
    );
  }

  @override
  bool shouldRepaint(_TogglePainter old) => old.t != t || !identical(old.jw, jw) || old.rtl != rtl;
}

/// A pill of 2–4 options with one jade indicator.
///
/// Motion: the indicator's leading edge sets off first and the trailing edge
/// catches up, so it stretches towards the new tab and ends its exact size
/// (300 ms); labels only change colour. Reduce motion: the indicator jumps.
class JwSegmented<T> extends StatefulWidget {
  const JwSegmented({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.onHaptic,
    this.reduceMotion,
    this.inset = false,
  });

  /// Value → label, in display order.
  final Map<T, String> segments;
  final T selected;
  final ValueChanged<T>? onChanged;
  final VoidCallback? onHaptic;
  final bool? reduceMotion;

  /// Sits inside a panel already: a quiet track instead of a second panel.
  final bool inset;

  @override
  State<JwSegmented<T>> createState() => _JwSegmentedState<T>();
}

class _JwSegmentedState<T> extends State<JwSegmented<T>> with SingleTickerProviderStateMixin {
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );
  late int _index = _indexOf(widget.selected);
  late double _fromStart = _index.toDouble(), _fromEnd = _index + 1.0;

  int _indexOf(T value) {
    final i = widget.segments.keys.toList().indexOf(value);
    return i < 0 ? 0 : i;
  }

  /// The indicator's edges, in segments.
  (double, double) get _edges {
    final v = _move.value;
    final lead = Curves.easeOutCubic.transform((v / 0.75).clamp(0.0, 1.0));
    final trail = Curves.easeInOutCubic.transform(((v - 0.12) / 0.88).clamp(0.0, 1.0));
    final forward = _index > _fromStart;
    final start = _fromStart + (_index - _fromStart) * (forward ? trail : lead);
    final end = _fromEnd + (_index + 1 - _fromEnd) * (forward ? lead : trail);
    return (start, end);
  }

  @override
  void didUpdateWidget(JwSegmented<T> old) {
    super.didUpdateWidget(old);
    final next = _indexOf(widget.selected);
    if (next == _index) return;
    // Start from wherever the indicator is, so quick taps never jump.
    final (s, e) = _edges;
    _fromStart = s;
    _fromEnd = e;
    _index = next;
    if (JwReduceMotion.of(context, widget.reduceMotion)) {
      _move.value = 1;
    } else {
      _move.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  void _pick(T k) {
    if (k == widget.selected) return;
    widget.onHaptic?.call();
    widget.onChanged?.call(k);
  }

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final reduce = JwReduceMotion.of(context, widget.reduceMotion);
    final keys = widget.segments.keys.toList();
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return DecoratedBox(
      decoration: widget.inset ? jw.clay(ClayLevel.flat, color: jw.disc) : jw.panelBox(radius: JwRadius.pill),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: CustomPaint(
          painter: _IndicatorPainter(_move, () => _edges, keys.length, jw.accent, rtl),
          child: Row(
            children: [
              for (final k in keys)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: k == widget.selected,
                    label: widget.segments[k],
                    excludeSemantics: true,
                    onTap: widget.onChanged == null ? null : () => _pick(k),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      onTap: widget.onChanged == null ? null : () => _pick(k),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 40),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: AnimatedDefaultTextStyle(
                                duration: reduce ? Duration.zero : JwMotion.quick,
                                style: jw.text.callout.copyWith(
                                  color: k == widget.selected ? jw.onAccent : jw.textPrimary,
                                ),
                                child: Text(widget.segments[k]!, maxLines: 1),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IndicatorPainter extends CustomPainter {
  _IndicatorPainter(Animation<double> move, this.edges, this.count, this.color, this.rtl) : super(repaint: move);

  final (double, double) Function() edges;
  final int count;
  final Color color;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final (s, e) = edges();
    final w = size.width / count;
    final left = rtl ? size.width - e * w : s * w;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(left, 0, (e - s) * w, size.height), Radius.circular(size.height / 2)),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_IndicatorPainter old) => true;
}
