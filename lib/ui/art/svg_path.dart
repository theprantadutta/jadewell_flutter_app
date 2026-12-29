import 'dart:ui';

/// Parses the subset of SVG path syntax the Koi Garden artwork uses:
/// absolute M, L, Q, C, A and Z, with implied repeats.
Path koiPath(String d) {
  final path = Path();
  final tokens = RegExp(r'[MLQCAZ]|-?(?:\d+\.?\d*|\.\d+)').allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0;
  var cmd = '';
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp('[A-Z]').hasMatch(tokens[i])) cmd = tokens[i++];
    switch (cmd) {
      case 'M':
        path.moveTo(n(), n());
        cmd = 'L';
      case 'L':
        path.lineTo(n(), n());
      case 'Q':
        path.quadraticBezierTo(n(), n(), n(), n());
      case 'C':
        path.cubicTo(n(), n(), n(), n(), n(), n());
      case 'A':
        final rx = n(), ry = n();
        final rotation = n(), large = n() != 0, sweep = n() != 0;
        path.arcToPoint(
          Offset(n(), n()),
          radius: Radius.elliptical(rx, ry),
          rotation: rotation,
          largeArc: large,
          clockwise: sweep,
        );
      case 'Z':
        path.close();
      default:
        throw FormatException('Unsupported path command "$cmd"', d);
    }
  }
  return path;
}
