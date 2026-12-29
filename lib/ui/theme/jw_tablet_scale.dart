import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// Tablets: the UI is laid out on a canvas about as tall as a phone's
/// (850–930) but wider (510–645), then scaled up to fill the screen. Text,
/// buttons and art grow with the device instead of floating small in empty
/// space, and screens use the extra width through [isTablet]. Phones are
/// untouched.
///
/// The device pixel ratio is raised by the same factor so text, clay
/// decorations and rasterised tiles stay sharp after the scale.
class JwTabletScale extends StatelessWidget {
  const JwTabletScale({super.key, required this.child});

  final Widget child;

  /// Android's tablet line (sw600dp), in the device's own logical pixels. The
  /// 8.7" Tab A9 (601 dp) is just over it; the largest phones are ~440.
  static const double deviceBreakpoint = 600;

  /// The same line on the canvas the UI is laid out on.
  static const double canvasBreakpoint = 500;

  /// Whether the UI around [context] is laid out for a tablet.
  static bool isTablet(BuildContext context) => MediaQuery.sizeOf(context).shortestSide >= canvasBreakpoint;

  /// Scale factor for a screen of [size] (1 = no scaling): 1.18 on the
  /// smallest tablets up to 1.6 on a 13" iPad.
  static double factorFor(Size size) {
    final side = size.shortestSide;
    if (side < deviceBreakpoint) return 1;
    return lerpDouble(1.18, 1.6, ((side - deviceBreakpoint) / (1032 - deviceBreakpoint)).clamp(0.0, 1.0))!;
  }

  /// The canvas the UI is laid out on for a screen of [size].
  static Size canvasFor(Size size) => size / factorFor(size);

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final f = factorFor(mq.size);
    if (f == 1) return child;
    final logical = mq.size / f;
    return MediaQuery(
      data: mq.copyWith(
        size: logical,
        devicePixelRatio: mq.devicePixelRatio * f,
        padding: mq.padding / f,
        viewPadding: mq.viewPadding / f,
        viewInsets: mq.viewInsets / f,
        systemGestureInsets: mq.systemGestureInsets / f,
      ),
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(size: logical, child: child),
      ),
    );
  }
}
