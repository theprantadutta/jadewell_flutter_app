import 'package:flutter/widgets.dart';

import '../art/svg_path.dart';
import '../theme/jw_theme.dart';

/// One star, filled with [color].
class JwStarPainter extends CustomPainter {
  const JwStarPainter(this.color);

  final Color color;

  static final Path _star = koiPath('M0-23L7-8 24-6 12 6 15 23 0 15-15 23-12 6-24-6-7-8Z');

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(size.shortestSide / 48)
      ..drawPath(
        _star,
        Paint()
          ..color = color
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawPath(
        _star,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(JwStarPainter old) => old.color != color;
}

/// Three small stars, the first [earned] in amber and the rest faint.
class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.earned, this.size = 13, this.gap = 2, this.semanticLabel});

  final int earned;
  final double size;
  final double gap;
  final String? semanticLabel;

  /// The ink of a star that wasn't earned.
  static Color emptyColor(JwTheme jw) => jw.textPrimary.withValues(alpha: 0.16);

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) SizedBox(width: gap),
            CustomPaint(size: Size.square(size), painter: JwStarPainter(i < earned ? jw.star : emptyColor(jw))),
          ],
        ],
      ),
    );
  }
}
