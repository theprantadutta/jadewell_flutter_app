import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/jw_raster_cache.dart';
import '../theme/jw_theme.dart';
import '../theme/jw_tokens.dart';
import 'reduce_motion.dart';

/// One tile position on the half-tile grid (a tile covers [x, x+2) × [y, y+2)
/// on layer [z]), as in `assets/layouts/*.json`.
@immutable
class SilhouetteTile {
  const SilhouetteTile(this.x, this.y, this.z);

  factory SilhouetteTile.fromJson(Map<String, Object?> j) =>
      SilhouetteTile((j['x']! as num).toInt(), (j['y']! as num).toInt(), (j['z']! as num).toInt());

  final int x;
  final int y;
  final int z;
}

/// A layout seen from above: one small square per tile in the theme's ink,
/// the raised layers in jade. [locked] draws it faint.
class JwSilhouette extends StatelessWidget {
  const JwSilhouette({super.key, required this.tiles, this.locked = false, this.semanticLabel});

  final List<SilhouetteTile> tiles;
  final bool locked;
  final String? semanticLabel;

  /// Alpha of a locked silhouette.
  static double lockedOpacity(JwTheme jw) => jw.isDark ? 0.3 : 0.38;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    // Drawn from a cached texture (one per layout, size and theme): a big
    // layout is well over a hundred squares.
    // Motion: unlocking, the shape fills in to full colour (360 ms); at rest
    // nothing runs. Reduce motion: a cut.
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    final paint = TweenAnimationBuilder<double>(
      tween: Tween(end: locked ? lockedOpacity(jw) : 1),
      duration: JwReduceMotion.of(context) ? Duration.zero : JwMotion.gentle,
      curve: JwMotion.standard,
      builder: (context, opacity, _) => CustomPaint(
        painter: _SilhouetteRasterPainter(tiles: tiles, colors: jw.colors, devicePixelRatio: dpr, opacity: opacity),
        size: Size.infinite,
      ),
    );
    return Semantics(
      image: true,
      label: semanticLabel,
      child: RepaintBoundary(child: paint),
    );
  }
}

class _SilhouetteRasterPainter extends CustomPainter {
  _SilhouetteRasterPainter({
    required this.tiles,
    required this.colors,
    required this.devicePixelRatio,
    required this.opacity,
  });

  final List<SilhouetteTile> tiles;
  final JwColors colors;
  final double devicePixelRatio;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (tiles.isEmpty || size.isEmpty) return;
    final scale = JwRasterCache.bucket(devicePixelRatio * math.max(1.0, canvasScale(canvas)));
    final raster = JwRasterCache.instance.obtain(
      _SilhouetteKey(tiles, size, colors, scale),
      (Offset.zero & size).inflate(3),
      scale,
      (c) => JwSilhouettePainter(tiles: tiles, colors: colors).paint(c, size),
    );
    if (raster != null) {
      raster.paint(canvas, Offset.zero, opacity: opacity);
      return;
    }
    if (opacity < 1) canvas.saveLayer(Offset.zero & size, JwBase.alphaPaint(opacity));
    JwSilhouettePainter(tiles: tiles, colors: colors).paint(canvas, size);
    if (opacity < 1) canvas.restore();
  }

  @override
  bool shouldRepaint(_SilhouetteRasterPainter old) =>
      !identical(old.tiles, tiles) ||
      old.colors != colors ||
      old.devicePixelRatio != devicePixelRatio ||
      old.opacity != opacity;
}

@immutable
class _SilhouetteKey {
  const _SilhouetteKey(this.tiles, this.size, this.colors, this.scale);
  final List<SilhouetteTile> tiles;
  final Size size;
  final JwColors colors;
  final double scale;

  @override
  bool operator ==(Object other) =>
      other is _SilhouetteKey &&
      identical(other.tiles, tiles) &&
      other.size == size &&
      identical(other.colors, colors) &&
      other.scale == scale;

  @override
  int get hashCode => Object.hash(identityHashCode(tiles), size, identityHashCode(colors), scale);
}

class JwSilhouettePainter extends CustomPainter {
  JwSilhouettePainter({required List<SilhouetteTile> tiles, required this.colors})
    : tiles = [...tiles]..sort((a, b) => a.z != b.z ? a.z - b.z : (a.y != b.y ? a.y - b.y : a.x - b.x));

  final List<SilhouetteTile> tiles;
  final JwColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (tiles.isEmpty) return;
    var minX = 1 << 30, minY = 1 << 30, maxX = -1, maxY = -1;
    for (final t in tiles) {
      minX = math.min(minX, t.x);
      minY = math.min(minY, t.y);
      maxX = math.max(maxX, t.x + 2);
      maxY = math.max(maxY, t.y + 2);
    }
    final unit = math.min(size.width / (maxX - minX), size.height / (maxY - minY));
    final origin = Offset((size.width - (maxX - minX) * unit) / 2, (size.height - (maxY - minY) * unit) / 2);
    final ground = Paint()..color = colors.textPrimary.withValues(alpha: 0.6);
    final raised = Paint()..color = colors.accent.withValues(alpha: 0.76);
    final radius = Radius.circular(unit * 0.3);
    for (final t in tiles) {
      final rect = Rect.fromLTWH(
        origin.dx + (t.x - minX) * unit,
        origin.dy + (t.y - minY) * unit,
        1.8 * unit,
        1.8 * unit,
      );
      canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), t.z > 0 ? raised : ground);
    }
  }

  @override
  bool shouldRepaint(JwSilhouettePainter old) => old.colors != colors || !identical(old.tiles, tiles);
}
