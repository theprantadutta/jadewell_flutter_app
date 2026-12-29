import 'package:flutter/widgets.dart';

/// The Garden Pair app mark on its jade plate, for headers. The plate's
/// rounded corners are part of the image.
class JwLogoTile extends StatelessWidget {
  const JwLogoTile({super.key, this.size = 52});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand/mark_light_512.png',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
    excludeFromSemantics: true,
  );
}
