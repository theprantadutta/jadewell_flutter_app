import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../theme/jw_raster_cache.dart';
import '../theme/jw_theme.dart';
import 'svg_path.dart';

/// The Koi Garden drawings, as plain canvas calls. Every shape is decoration:
/// the widgets below ignore pointers and stay out of the semantics tree.
abstract final class KoiArt {
  static const _deg = math.pi / 180;

  static final Path _petalOuter = koiPath('M0 0Q-21-17 0-37Q21-17 0 0');
  static final Path _petalInner = koiPath('M0 0Q-15-13 0-23Q15-13 0 0');
  static final Path _lily = koiPath('M0 0L49-10A50 50 0 1 0 48 14Z');
  static final Path _vein = koiPath('M0 0Q22-5 46 0Q22-2 0 0');
  static final Path _drift = koiPath('M0 0Q-11-6 0-17Q10-6 0 0');
  static final Path _pad = koiPath('M0 0L43-12A45 45 0 1 0 44 10Z');
  static final Path _lotusPetal = koiPath('M0 0Q-19-19 0-33Q19-19 0 0');
  static final Path _tail = koiPath(
    'M-49 8Q-103-16-115 31Q-113 55-144 53L-123 43L-145 34Q-128 40-121 23Q-109-17-60-13',
  );
  static final Path _fins = koiPath('M-13-12Q-36-50-51-32L-37-8M-9 11Q-26 51-46 39L-32 6');
  static final Path _body = koiPath('M-101 7C-28-17-23-40 19-28C59-18 53 22 16 28Q-9 34-49 11Q-66 4-101 7');
  static final Path _patches = koiPath(
    'M4-30Q26-29 32-18Q19 12 4 7Q-13 3 4-30M-45-12L-26-22Q-8-13-22 6L-35 17L-50 11Z',
  );

  static void _at(Canvas canvas, Offset at, double scale, double degrees, VoidCallback draw) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(degrees * _deg)
      ..scale(scale);
    draw();
    canvas.restore();
  }

  static void _spin(Canvas canvas, double degrees, Path path, Color color) {
    canvas
      ..save()
      ..rotate(degrees * _deg)
      ..drawPath(path, Paint()..color = color)
      ..restore();
  }

  /// A water-lily blossom, 74 across at [scale] 1. [open] 0 (bud) … 1.
  static void bloom(Canvas canvas, Offset at, double scale, KoiInks inks, {double open = 1}) {
    _at(canvas, at, scale, 0, () {
      final outer = 0.35 + 0.65 * open, inner = 0.5 + 0.5 * open;
      canvas
        ..save()
        ..scale(outer);
      for (var j = 0; j < 10; j++) {
        _spin(canvas, 36.0 * j, _petalOuter, j.isOdd ? inks.petalDeep : inks.petalPale);
      }
      canvas
        ..restore()
        ..save()
        ..scale(inner);
      for (var j = 0; j < 7; j++) {
        _spin(canvas, 51.0 * j, _petalInner, inks.petalInner);
      }
      canvas
        ..restore()
        ..drawCircle(Offset.zero, 8 * inner, Paint()..color = inks.bloomHeart);
    });
  }

  /// A veined lily pad of radius 50 at [scale] 1, optionally in [flower].
  static void lily(Canvas canvas, Offset at, double scale, double degrees, KoiInks inks, {bool flower = false}) {
    _at(canvas, at, scale, 0, () {
      canvas
        ..save()
        ..rotate(degrees * _deg)
        ..drawPath(_lily, Paint()..color = inks.lily);
      for (var j = 0; j < 7; j++) {
        _spin(canvas, 40.0 + 43 * j, _vein, inks.lilyVein);
      }
      canvas.restore();
      if (flower) bloom(canvas, const Offset(-9, 6), 0.76, inks);
    });
  }

  /// One loose petal.
  static void drift(Canvas canvas, Offset at, double degrees, KoiInks inks) =>
      _at(canvas, at, 1, degrees, () => canvas.drawPath(_drift, Paint()..color = inks.drift));

  /// A koi, about 200 long at [scale] 1, swimming towards +x. [sway] in
  /// −1…1 bends the tail.
  static void koi(Canvas canvas, Offset at, double degrees, double scale, KoiInks inks, {double sway = 0}) {
    _at(canvas, at, scale, degrees, () {
      canvas
        ..save()
        ..translate(-55, 0)
        ..rotate(sway * 10 * _deg)
        ..translate(55, 0)
        ..drawPath(_tail, Paint()..color = inks.koiFin)
        ..restore()
        ..drawPath(_fins, Paint()..color = inks.koiFin)
        ..drawPath(_body, Paint()..color = inks.koiBody)
        ..drawPath(_patches, Paint()..color = inks.koiPatch);
      final eye = Paint()..color = inks.koiEye;
      canvas
        ..drawCircle(const Offset(31, -12), 3, eye)
        ..drawCircle(const Offset(31, 12), 3, eye);
    });
  }

  static void _padAt(Canvas canvas, Offset at, double scale, Color color) =>
      _at(canvas, at, scale, 0, () => canvas.drawPath(_pad, Paint()..color = color));

  /// The size of the koi scene's canvas.
  static const Size scene = Size(390, 240);

  /// Two koi circling, on a [scene]-sized canvas.
  ///
  /// [arrive] 0…1 plays them in: the water rings widen from the centre, the
  /// koi glide along their own line, then the pads and the lotus settle. 1 is
  /// the finished drawing.
  static void koiScene(Canvas canvas, KoiInks inks, {double arrive = 1, bool rings = true}) {
    double part(double from, double to) =>
        Curves.easeOutCubic.transform(((arrive - from) / (to - from)).clamp(0.0, 1.0));
    if (rings) {
      for (var j = 0; j < 6; j++) {
        final p = part(0.06 * j, 0.06 * j + 0.6);
        if (p == 0) continue;
        final s = 0.7 + 0.3 * p;
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(195, 135), width: 2 * (55 + j * 41) * s, height: 2 * (28 + j * 21) * s),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = inks.sceneRing.withValues(alpha: inks.sceneRing.a * p),
        );
      }
    }
    final swim = part(0.05, 0.85);
    final away = 1 - swim;
    final sway = math.sin(swim * math.pi * 3) * away;
    // Each koi comes in along the direction it faces.
    Offset from(Offset end, double degrees) =>
        end - Offset(math.cos(degrees * _deg), math.sin(degrees * _deg)) * (110 * away);
    final fade = part(0, 0.35);
    if (fade > 0) {
      if (fade < 1) canvas.saveLayer(null, JwBase.alphaPaint(fade));
      koi(canvas, from(const Offset(240, 85), -22), -22, 1, inks, sway: sway);
      koi(canvas, from(const Offset(147, 157), 158), 158, 0.82, inks, sway: -sway);
      if (fade < 1) canvas.restore();
    }
    final pads = part(0.35, 0.85);
    if (pads > 0) {
      final grow = 0.8 + 0.2 * pads;
      final alpha = pads.clamp(0.0, 1.0);
      Color a(Color c) => c.withValues(alpha: c.a * alpha);
      _padAt(canvas, const Offset(35, 47), grow, a(inks.padDeep));
      _padAt(canvas, const Offset(75, 81), 0.56 * grow, a(inks.padFresh));
      _padAt(canvas, const Offset(351, 180), grow, a(inks.padDeep));
      _padAt(canvas, const Offset(306, 215), 0.6 * grow, a(inks.padFresh));
    }
    final lotus = part(0.5, 1);
    if (lotus > 0) {
      _at(canvas, const Offset(57, 56), 0.4 + 0.6 * lotus, 0, () {
        for (var j = 0; j < 9; j++) {
          _spin(canvas, 40.0 * j, _lotusPetal, j.isOdd ? inks.lotusBlush : inks.lotusPale);
        }
        canvas.drawCircle(Offset.zero, 7, Paint()..color = inks.lotusHeart);
      });
    }
  }
}

/// What the pond shows around the edges of a screen.
enum PondDecor {
  /// Water only (screens that draw their own koi scene).
  water,

  /// Lily pads low on the right and high on the left (lists and settings).
  page,

  /// [page] without the lower pads, for pages with small print at the bottom.
  pageTop,

  /// Pads in all four corners, framing the board.
  board,
}

/// The pond behind every screen: a gradient, water rings and [decor] kept to
/// the margins.
///
/// Static. It is rendered once into a cached texture and sits behind its own
/// [RepaintBoundary], so nothing above it ever redraws it.
class PondBackground extends StatelessWidget {
  const PondBackground({super.key, this.child, this.decor = PondDecor.page});

  final Widget? child;
  final PondDecor decor;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final mq = MediaQuery.maybeOf(context);
    final paint = IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: PondPainter(
              jw,
              decor: decor,
              topInset: mq?.viewPadding.top ?? 0,
              devicePixelRatio: mq?.devicePixelRatio,
            ),
          ),
        ),
      ),
    );
    if (child == null) return paint;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(child: paint),
        child!,
      ],
    );
  }
}

/// Paints the pond. The design canvas is 390 × 824: anything in its left half
/// keeps its distance to the left edge, the right half to the right edge, and
/// likewise top and bottom, so pads stay in the corners on any screen.
class PondPainter extends CustomPainter {
  PondPainter(this.jw, {this.decor = PondDecor.page, this.topInset = 0, this.devicePixelRatio});

  final JwTheme jw;
  final PondDecor decor;
  final double topInset;

  /// When set, the pond is drawn from a cached texture at this ratio.
  final double? devicePixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final dpr = devicePixelRatio;
    if (dpr != null) {
      // Soft shapes: 2× is plenty, and keeps a full screen near 5 MB.
      final scale = JwRasterCache.bucket(math.min(dpr, 2) * math.max(1.0, canvasScale(canvas)));
      final raster = JwRasterCache.instance.obtain(
        (PondPainter, size, decor, jw.isDark, topInset, scale),
        Offset.zero & size,
        scale,
        (c) => _draw(c, size),
      );
      if (raster != null) return raster.paint(canvas, Offset.zero);
    }
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    _draw(canvas, size);
    canvas.restore();
  }

  static Shader gradient(JwTheme jw, Rect rect) {
    if (!jw.isDark) {
      return ui.Gradient.linear(
        rect.topCenter,
        rect.bottomCenter,
        [jw.bgTop, jw.bgMid, jw.bgBottom],
        const [0, 0.6, 1],
      );
    }
    // CSS `radial-gradient(ellipse at 60% 46%, … 76%)`: farthest-corner.
    final c = Offset(rect.left + rect.width * 0.6, rect.top + rect.height * 0.46);
    final rx = rect.width * 0.6 * math.sqrt2, ry = rect.height * 0.54 * math.sqrt2;
    final m = Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(1, ry / rx, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
    return ui.Gradient.radial(c, rx, [jw.bgTop, jw.bgBottom], const [0, 0.76], TileMode.clamp, m.storage);
  }

  void _draw(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inks = jw.koi;
    canvas.drawRect(rect, Paint()..shader = gradient(jw, rect));
    if (decor == PondDecor.water) return;

    final s = (size.shortestSide / 390).clamp(0.8, 1.5);
    // The design's status bar is 43 tall.
    final top = topInset - 43 * s;
    Offset at(double x, double y) => Offset(
      x < 195 ? x * s : size.width - (390 - x) * s,
      y < 383 ? y * s + math.max(-20.0, top) : size.height - (824 - y) * s,
    );

    final centre = Offset(size.width / 2, size.height * 383 / 824);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = inks.ring;
    final wide = size.width / 390;
    final tall = size.height / 824;
    for (var j = 0; j < 8; j++) {
      canvas.drawOval(
        Rect.fromCenter(center: centre, width: 2 * (55 + j * 38) * wide, height: 2 * (90 + j * 41) * tall),
        ring,
      );
    }
    for (var j = 0; j < 24; j++) {
      canvas.drawCircle(
        Offset((j * 73 % 390) * wide, (150 + j * 113 % 551) * tall),
        (1 + j % 4) * s,
        Paint()..color = inks.bubble,
      );
    }
    void lily(double x, double y, double k, double a, [bool flower = false]) =>
        KoiArt.lily(canvas, at(x, y), k * s, a, inks, flower: flower);
    if (decor == PondDecor.board) {
      lily(30, 181, 1.05, -20, true);
      lily(85, 151, .46, 120);
      lily(375, 209, .84, 165);
      lily(328, 175, .45, -45, true);
      lily(374, 622, 1.07, -100, true);
      lily(311, 655, .6, 165);
      lily(2, 638, .77, -20);
      KoiArt.bloom(canvas, at(45, 662), .4 * s, inks);
    } else {
      if (decor == PondDecor.page) {
        lily(380, 705, 1.52, -90, true);
        lily(300, 769, .76, 190);
      }
      lily(13, 175, .83, -20, true);
    }
    for (var j = 0; j < 10; j++) {
      final x = j.isOdd ? 348.0 - j * 5 : 14.0 + j * 7;
      KoiArt.drift(canvas, Offset(at(x, 0).dx, (235 + j * 45) * tall), 41.0 * j, inks);
    }
  }

  @override
  bool shouldRepaint(PondPainter old) =>
      !identical(old.jw, jw) ||
      old.decor != decor ||
      old.topInset != topInset ||
      old.devicePixelRatio != devicePixelRatio;
}

/// The two koi, 390 × 240 scaled to the available width. Give it [arrive] to
/// play them in once; without it the finished drawing is one cached texture.
class KoiScene extends StatelessWidget {
  const KoiScene({super.key, this.arrive, this.width});

  final Animation<double>? arrive;
  final double? width;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: SizedBox(
        width: width,
        child: AspectRatio(
          aspectRatio: KoiArt.scene.width / KoiArt.scene.height,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _KoiScenePainter(context.jw.koi, arrive, MediaQuery.maybeDevicePixelRatioOf(context) ?? 1),
            ),
          ),
        ),
      ),
    ),
  );
}

class _KoiScenePainter extends CustomPainter {
  _KoiScenePainter(this.inks, this.arrive, this.dpr) : super(repaint: arrive);

  final KoiInks inks;
  final Animation<double>? arrive;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final k = size.width / KoiArt.scene.width;
    final t = arrive?.value ?? 1;
    if (t >= 1) {
      final scale = JwRasterCache.bucket(dpr * k * math.max(1.0, canvasScale(canvas)));
      final raster = JwRasterCache.instance.obtain(
        (_KoiScenePainter, inks.night, scale),
        // Rings, pads and tails may leave the canvas a little.
        const Rect.fromLTRB(-70, -20, 460, 300),
        scale,
        (c) => KoiArt.koiScene(c, inks),
      );
      if (raster != null) {
        canvas
          ..save()
          ..scale(k);
        raster.paint(canvas, Offset.zero);
        canvas.restore();
        return;
      }
    }
    canvas
      ..save()
      ..scale(k);
    KoiArt.koiScene(canvas, inks, arrive: t);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_KoiScenePainter old) => old.inks != inks || old.arrive != arrive || old.dpr != dpr;
}

/// The blossom that leads dialogs and quiet moments. [open] plays it from bud
/// to flower.
class KoiBloom extends StatelessWidget {
  const KoiBloom({super.key, this.size = 66, this.open});

  final double size;
  final Animation<double>? open;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(size: Size.square(size), painter: _BloomPainter(context.jw.koi, open)),
      ),
    ),
  );
}

class _BloomPainter extends CustomPainter {
  _BloomPainter(this.inks, this.open) : super(repaint: open);

  final KoiInks inks;
  final Animation<double>? open;

  @override
  void paint(Canvas canvas, Size size) => KoiArt.bloom(
    canvas,
    size.center(Offset.zero),
    size.shortestSide / 78,
    inks,
    open: (open?.value ?? 1).clamp(0.0, 1.2),
  );

  @override
  bool shouldRepaint(_BloomPainter old) => old.inks != inks || old.open != open;
}
