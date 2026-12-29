import 'dart:math' as math;

import 'package:flutter/rendering.dart';

import '../../theme/jw_fonts.dart';
import '../../theme/jw_palette.dart';
import 'tile_face_spec.dart';

/// Greyscale matrix (used for the readability proof).
const List<double> kGreyscaleMatrix = [
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 1, 0,
];

/// Paints one face's glyphs into its glyph box (the canvas size). Geometry
/// comes from `tile-faces.json`; sizes scale with the box.
///
/// Circles are rings (the 1 is a bullseye), bamboo are split capsules,
/// characters a numeral over 萬, winds and dragons a single glyph (white
/// dragon: a blue frame), flowers and seasons a glyph with its index
/// bottom-right. Blocked tiles pass [glyphOpacity].
class TileFacePainter extends CustomPainter {
  const TileFacePainter(this.face, {this.glyphOpacity = 1});

  final TileFaceSpec face;
  final double glyphOpacity;

  static const Size glyphBox = Size(22.2, 28.9);

  @override
  void paint(Canvas canvas, Size size) {
    final dim = glyphOpacity < 1;
    if (dim) canvas.saveLayer((Offset.zero & size).inflate(4), JwBase.alphaPaint(glyphOpacity));
    final k = size.width / glyphBox.width;
    switch (face.kind) {
      case TileKind.circles:
        _circles(canvas, size, k);
      case TileKind.bamboo:
        _bamboo(canvas, size, k);
      case TileKind.characters:
        _text(canvas, face.glyph!, 13 * k, JwFaceInks.blue, Offset(size.width / 2, size.height * 0.24));
        _text(canvas, '萬', 13.5 * k, JwFaceInks.red, Offset(size.width / 2, size.height * 0.75));
      case TileKind.wind:
        _text(canvas, face.glyph!, 21 * k, _wind(face.glyph!), size.center(Offset.zero));
      case TileKind.dragon:
        if (face.isWhiteDragon) {
          _whiteDragon(canvas, size, k);
        } else {
          final c = face.glyph == '中' ? JwFaceInks.red : JwFaceInks.green;
          _text(canvas, face.glyph!, 21 * k, c, size.center(Offset.zero));
        }
      case TileKind.flower:
      case TileKind.season:
        final c = face.kind == TileKind.flower ? JwFaceInks.green : JwFaceInks.amber;
        _text(canvas, face.glyph!, 19 * k, c, Offset(size.width * 0.46, size.height * 0.44));
        if (face.index != null) {
          _text(
            canvas,
            face.index!,
            8 * k,
            c,
            Offset(size.width + 1.4 * k, size.height + 1.6 * k),
            family: JwFonts.ui,
            anchor: Alignment.bottomRight,
          );
        }
    }
    if (dim) canvas.restore();
  }

  /// Each wind keeps one colour, a second cue beside its glyph.
  static Color _wind(String glyph) => switch (glyph) {
    '南' => JwFaceInks.blue,
    '西' => JwFaceInks.red,
    _ => JwFaceInks.green,
  };

  void _circles(Canvas canvas, Size size, double k) {
    final n = face.elements.length;
    final white = Paint()..color = JwFaceInks.white;
    if (n == 1) {
      final c = size.center(Offset.zero);
      final red = Paint()..color = JwFaceInks.red;
      canvas
        ..drawCircle(c, 9.6 * k, red)
        ..drawCircle(c, 5.9 * k, white)
        ..drawCircle(c, 3.9 * k, red);
      return;
    }
    final r = (n <= 6 ? 3.9 : 3.3) * k;
    for (final e in face.elements) {
      final c = Offset(size.width * e.x / 100, size.height * e.y / 100);
      canvas
        ..drawCircle(c, r, Paint()..color = JwFaceInks.element(e.colour))
        ..drawCircle(c, r * 0.42, white);
    }
  }

  void _bamboo(Canvas canvas, Size size, double k) {
    final n = face.elements.length;
    final (w, h) = switch (n) {
      1 => (8.4 * k, 23.0 * k),
      <= 6 => (5.7 * k, 11.4 * k),
      8 => (4.6 * k, 10.4 * k),
      _ => (5.2 * k, 8.2 * k),
    };
    for (final e in face.elements) {
      final r = Rect.fromCenter(center: Offset(size.width * e.x / 100, size.height * e.y / 100), width: w, height: h);
      final red = e.colour == 'r' || e.colour == 'c3';
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(r, Radius.circular(math.min(w * 0.33, 2.6 * k))),
          Paint()..color = red ? JwFaceInks.bambooRed : JwFaceInks.bamboo,
        )
        ..drawLine(
          r.centerLeft,
          r.centerRight,
          Paint()
            ..color = JwFaceInks.white
            ..strokeWidth = 0.95 * k,
        );
    }
  }

  void _whiteDragon(Canvas canvas, Size size, double k) {
    final stroke = 2.3 * k;
    final r = Rect.fromCenter(center: size.center(Offset.zero), width: size.width * 0.62, height: size.height * 0.70);
    canvas.drawRRect(
      RRect.fromRectAndRadius(r.deflate(stroke / 2), Radius.circular(3.4 * k)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = JwFaceInks.blue,
    );
  }

  static final Map<String, TextPainter> _textCache = {};

  static void _text(
    Canvas canvas,
    String text,
    double fontSize,
    Color color,
    Offset at, {
    FontWeight weight = FontWeight.w700,
    String family = JwFonts.glyph,
    Alignment anchor = Alignment.center,
  }) {
    final key = '$text|${fontSize.toStringAsFixed(2)}|${color.toARGB32()}|${weight.value}|$family';
    final tp = _textCache[key] ??= (TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: family,
          fontSize: fontSize,
          fontWeight: weight,
          color: color,
          height: 1,
          leadingDistribution: TextLeadingDistribution.even,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout());
    if (_textCache.length > 600) _textCache.remove(_textCache.keys.first);
    final dx = at.dx - tp.width * (anchor.x + 1) / 2;
    final dy = at.dy - tp.height * (anchor.y + 1) / 2;
    tp.paint(canvas, Offset(dx, dy));
  }

  /// Drops cached text layouts (call after fonts load in tests).
  static void clearTextCache() => _textCache.clear();

  @override
  bool shouldRepaint(TileFacePainter old) => old.face.id != face.id || old.glyphOpacity != glyphOpacity;
}
