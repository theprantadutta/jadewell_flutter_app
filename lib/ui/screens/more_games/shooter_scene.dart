import 'dart:math' as math;
import 'dart:typed_data' show Float64List;

import 'package:material_ui/material_ui.dart';

import '../../theme/promo_colors.dart';
import '../../widgets/reduce_motion.dart';
import 'shooter_pixels.dart';

/// Space Shooter Classic playing by itself on its green LCD: the ship weaves
/// and fires, saucers drift in and pop, the hills roll by.
///
/// Motion: one 9 s loop that joins up at its end. Reduce motion: one still.
class ShooterScene extends StatefulWidget {
  const ShooterScene({super.key});

  @override
  State<ShooterScene> createState() => _ShooterSceneState();
}

class _ShooterSceneState extends State<ShooterScene> with SingleTickerProviderStateMixin {
  late final _loop = AnimationController(vsync: this, duration: const Duration(seconds: 9), value: 0.2);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (JwReduceMotion.of(context)) {
      _loop
        ..stop()
        ..value = 0.2;
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(painter: _ShooterPainter(_loop), child: const SizedBox.expand()),
    ),
  );
}

class _ShooterPainter extends CustomPainter {
  _ShooterPainter(this.t) : super(repaint: t);

  final Animation<double> t;

  /// The scene is this many LCD pixels wide; its height follows the box.
  static const double _w = 150;

  /// Everything repeats a whole number of times in one loop.
  static const _shots = 12;
  static const _hills = 300.0;

  static final _ship = _path(kShooterShip);
  static final _saucer = _path(kShooterSaucer);
  static final _word = Path()
    ..addPath(_path(kShooterWordTop), Offset.zero)
    ..addPath(_path(kShooterWordMid), const Offset(0, 9))
    ..addPath(_path(kShooterWordLow), const Offset(0, 19), matrix4: _scaled(0.5));
  static final _near = _hillPath(6, 3.4, 1.7, 0);
  static final _far = _hillPath(14, 5.5, 2.6, 2);

  static final _ink = Paint()..color = ShooterLcd.ink;
  static final _soft = Paint()..color = ShooterLcd.ground;
  static final _farPaint = Paint()..color = ShooterLcd.far;

  static Float64List _scaled(double k) => Matrix4.diagonal3Values(k, k, 1).storage;

  /// Lit pixels as one path, runs joined.
  static Path _path(List<String> rows) {
    final p = Path();
    for (var y = 0; y < rows.length; y++) {
      for (final run in RegExp('#+').allMatches(rows[y])) {
        p.addRect(Rect.fromLTRB(run.start.toDouble(), y.toDouble(), run.end.toDouble(), y + 1.0));
      }
    }
    return p;
  }

  /// Stepped hills, twice as long as they roll, so the seam never shows.
  static Path _hillPath(double base, double a, double b, double phase) {
    final p = Path()..moveTo(0, 0);
    for (var x = 0.0; x < _hills * 2; x += 2) {
      final r = x / _hills * 2 * math.pi;
      final h = (base + a * math.sin(r * 5 + phase) + b * math.sin(r * 13 + phase * 2)).roundToDouble();
      p
        ..lineTo(x, -h)
        ..lineTo(x + 2, -h);
    }
    return p
      ..lineTo(_hills * 2, 0)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final k = size.width / _w, h = size.height / k, time = t.value;
    double wave(int times, [double phase = 0]) => math.sin((time * times + phase) * 2 * math.pi);

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          radius: 0.9,
          colors: [ShooterLcd.light, ShooterLcd.screen, ShooterLcd.edge],
          stops: [0, 0.6, 1],
        ).createShader(Offset.zero & size),
    );
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(k);

    // Stars, slower than the hills.
    for (var i = 0; i < 16; i++) {
      final x = (i * 47.0 + 13 - time * _w * (1 + i % 2)) % _w;
      canvas.drawRect(Rect.fromLTWH(x, 4 + (i * 29.0) % math.max(8, h - 24), 1, 1), _soft);
    }

    void draw(Path p, double x, double y, Paint paint, [double s = 1]) {
      canvas
        ..save()
        ..translate(x, y)
        ..scale(s)
        ..drawPath(p, paint)
        ..restore();
    }

    draw(_far, -time * _hills, h, _farPaint);
    draw(_near, -(time * _hills * 2 % _hills), h, _soft);

    // The wordmark, then the fight in the open sky under and beside it.
    final word = math.min(1.35, (h - 40) / 24).clamp(0.8, 1.35);
    draw(_word, 9, 8, _ink, word);

    final top = 8 + 26 * word;
    final lane = ((top + h - 14) / 2).clamp(0.0, h);
    final amp = math.max(2.0, (h - 14 - top) / 2 - 8);
    double shipY(double at) => lane + amp * math.sin(at * 2 * 2 * math.pi) - 7.5;
    draw(_ship, 16 + 2 * wave(3), shipY(time), _ink);
    // Exhaust flicker.
    if ((time * 90).floor().isEven) {
      canvas.drawRect(Rect.fromLTWH(10 + 2 * wave(3), shipY(time) + 7, 4, 1), _ink);
    }

    // Shots leave the nose and keep the height they were fired at.
    for (var i = 0; i < _shots; i++) {
      final fired = i / _shots;
      final age = (time - fired) % 1.0;
      final x = 38 + age * 9 * 62;
      if (x < _w) canvas.drawRect(Rect.fromLTWH(x, shipY(fired) + 7, 5, 1), _ink);
    }

    // Three saucers, each in and out once per loop; popped at the end.
    for (var i = 0; i < 3; i++) {
      final age = (time * 2 + i / 3) % 1.0;
      final x = _w + 4 - age * 70;
      final y = 9 + i * (h - 34) / 3 + 3 * wave(4, i / 3);
      if (age < 0.86) {
        draw(_saucer, x, y, _ink);
      } else {
        final burst = (age - 0.86) / 0.14;
        for (var a = 0; a < 8; a++) {
          final d = Offset.fromDirection(a * math.pi / 4, 2 + 7 * burst);
          canvas.drawRect(
            Rect.fromCenter(center: Offset(x + 7, y + 4) + d, width: 1.6, height: 1.6),
            burst < 0.6 ? _ink : _soft,
          );
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShooterPainter old) => old.t != t;
}
