import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'jw_tokens.dart';

/// Theme-independent base colours. With the tokens, the only place literal
/// colours live, so painters can mix with white/black and build alpha-only
/// paints without hard-coding colours elsewhere
/// (`test/theme/no_hardcoded_colors_test.dart`).
abstract final class JwBase {
  static const white = Color(0xFFFFFFFF);
  static const black = Color(0xFF000000);

  /// Fully transparent (modal backgrounds, empty fills).
  static const transparent = Color(0x00000000);

  /// A colour whose only meaningful channel is alpha: for `saveLayer` /
  /// `drawImage` paints that fade content by [opacity].
  static Color alpha(double opacity) => Color.fromRGBO(0, 0, 0, opacity.clamp(0.0, 1.0));

  /// `Paint` that fades a layer or image by [opacity].
  static Paint alphaPaint(double opacity) => Paint()..color = alpha(opacity);

  /// Parses `#RRGGBB` (or `RRGGBB`); null when absent or malformed.
  static Color? fromHex(String? hex) {
    if (hex == null) return null;
    final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(hex.trim());
    if (m == null) return null;
    return Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
  }
}

/// Tile face inks, the same in both themes: glyphs always sit on a pale face.
abstract final class JwFaceInks {
  static const red = Color(0xFFCB3D35);
  static const green = Color(0xFF007858);
  static const blue = Color(0xFF284D96);
  static const bamboo = Color(0xFF007350);
  static const bambooRed = Color(0xFFCA4234);

  /// Seasons: any season matches any other, so they share one colour that no
  /// other group uses.
  static const amber = Color(0xFF9A5200);
  static const white = Color(0xFFFFFFFF);

  /// `tile-faces.json` element colour keys → ink.
  static Color element(String key) => switch (key) {
    'c1' => blue,
    'c2' || 'g' => green,
    'c3' || 'r' => red,
    'b' => bamboo,
    _ => blue,
  };

  static Color lighten(Color c, double t) => Color.lerp(c, JwBase.white, t)!;
  static Color darken(Color c, double t) => Color.lerp(c, JwBase.black, t)!;
}

/// The Koi Garden artwork's colours. [KoiInks.day] is the drawing as made;
/// [KoiInks.night] mutes it for the dark pond (and darkens the big pads).
@immutable
class KoiInks {
  const KoiInks({required this.night});

  static const day = KoiInks(night: false);
  static const dark = KoiInks(night: true);

  final bool night;

  Color get koiBody => _tone(const Color(0xFFFFFEF2));
  Color get koiPatch => _tone(const Color(0xFFFF6944));
  Color get koiFin => _tone(const Color(0xFF58B5A4));
  Color get koiEye => const Color(0xFF073D47);
  Color get padDeep => _tone(const Color(0xFF399D84));
  Color get padFresh => _tone(const Color(0xFF7AC899));
  Color get lotusPale => _tone(const Color(0xFFFFF1EB));
  Color get lotusBlush => _tone(const Color(0xFFFFD5CE));
  Color get lotusHeart => _tone(const Color(0xFFFFAC56));
  Color get petalDeep => _tone(const Color(0xFFFF98A4));
  Color get petalPale => _tone(const Color(0xFFFFC4C9));
  Color get petalInner => _tone(const Color(0xFFFFF0E7));
  Color get bloomHeart => _tone(const Color(0xFFFFAD48));
  Color get lily => _tone(night ? const Color(0xFF247464) : const Color(0xFF68C5A1));
  Color get lilyVein => const Color(0x42FFFFFF);
  Color get drift => _tone(const Color(0xABFFB0A9));
  Color get bubble => night ? const Color(0x3D85DFCC) : const Color(0xABFFFFFF);
  Color get ring => night ? const Color(0x1AFFFFFF) : const Color(0x75FFFFFF);
  Color get sceneRing => night ? const Color(0x1AFFFFFF) : const Color(0x99FFFFFF);

  /// `saturate(.85) brightness(.92)` at night, unchanged by day.
  Color _tone(Color c) {
    if (!night) return c;
    const s = 0.85, b = 0.92;
    double mix(double lr, double lg, double lb) => ((lr * c.r + lg * c.g + lb * c.b) * b).clamp(0.0, 1.0);
    return Color.from(
      alpha: c.a,
      red: mix(0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s),
      green: mix(0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s),
      blue: mix(0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s),
    );
  }

  @override
  bool operator ==(Object other) => other is KoiInks && other.night == night;

  @override
  int get hashCode => night.hashCode;
}

/// The player colours a profile can wear, as flat fills.
abstract final class JwFills {
  /// The fill of a layout or player by index.
  static JwFill at(int index) => JwFill.all[index % JwFill.all.length];
}
