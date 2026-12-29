// Jadewell · Koi Garden design tokens.
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// The colours of one theme. Light is a pale pond in daylight, dark the same
/// pond at night.
class JwColors {
  const JwColors({
    required this.bgTop,
    required this.bgMid,
    required this.bgBottom,
    required this.surface,
    required this.panel,
    required this.panelBorder,
    required this.panelShadow,
    required this.sheet,
    required this.disc,
    required this.divider,
    required this.field,
    required this.fieldBorder,
    required this.track,
    required this.pressed,
    required this.ripple,
    required this.tileFace,
    required this.tileStroke,
    required this.tileEdge,
    required this.tileBlocked,
    required this.tileBlockedStroke,
    required this.tileBlockedEdge,
    required this.tileHot,
    required this.tileHotStroke,
    required this.tileHotEdge,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.switchOn,
    required this.star,
    required this.textPrimary,
    required this.textMuted,
    required this.success,
    required this.warning,
    required this.danger,
    required this.onDanger,
    required this.shadow,
    required this.scrim,
    required this.blockedFaceOpacity,
  });

  /// Page background, top / middle / bottom (dark: centre, centre, rim).
  final Color bgTop, bgMid, bgBottom;

  /// An opaque stand-in for the background (scaffolds, first frames).
  final Color surface;

  /// Floating panels, their hairline and their soft shadow. Translucent: the
  /// pond shows through.
  final Color panel, panelBorder, panelShadow;

  /// Dialogs and sheets (opaque).
  final Color sheet;

  /// The round well behind list and dialog icons.
  final Color disc;
  final Color divider, field, fieldBorder;

  /// Progress and switched-off tracks.
  final Color track;

  /// Ink laid over a pressed panel.
  final Color pressed;

  /// Water rings.
  final Color ripple;

  /// Tiles: free, blocked and hot (selected or hinted).
  final Color tileFace, tileStroke, tileEdge;
  final Color tileBlocked, tileBlockedStroke, tileBlockedEdge;
  final Color tileHot, tileHotStroke, tileHotEdge;

  final Color accent, onAccent, accentSoft, switchOn, star;
  final Color textPrimary, textMuted;
  final Color success, warning, danger, onDanger;

  /// Drop shadow under tiles and lifted objects.
  final Color shadow;
  final Color scrim;

  /// Glyph opacity on blocked tiles.
  final double blockedFaceOpacity;

  static const light = JwColors(
    bgTop: Color(0xFFCDF2E7),
    bgMid: Color(0xFFEDF9F2),
    bgBottom: Color(0xFFC2E9E2),
    surface: Color(0xFFDFF5EC),
    panel: Color(0xBEFFFFFF),
    panelBorder: Color(0x85FFFFFF),
    panelShadow: Color(0x10005A59),
    sheet: Color(0xFFEFFAF4),
    disc: Color(0x4283D7B9),
    divider: Color(0x30699D97),
    field: Color(0xBEFFFFFF),
    fieldBorder: Color(0x66559991),
    track: Color(0x33377A78),
    pressed: Color(0x14006F70),
    ripple: Color(0x75FFFFFF),
    tileFace: Color(0xFFFFFEF7),
    tileStroke: Color(0xFFFFFFFF),
    tileEdge: Color(0xFF609E94),
    tileBlocked: Color(0xFFACD7CA),
    tileBlockedStroke: Color(0x55306A70),
    tileBlockedEdge: Color(0xFF75AFA7),
    tileHot: Color(0xFFFFE7A3),
    tileHotStroke: Color(0xFFE07713),
    tileHotEdge: Color(0xFFE79232),
    accent: Color(0xFF006F70),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFC4E9DD),
    switchOn: Color(0xFF079B88),
    star: Color(0xFFE99832),
    textPrimary: Color(0xFF084D50),
    textMuted: Color(0xFF336E6F),
    success: Color(0xFF007858),
    warning: Color(0xFF9A5B00),
    danger: Color(0xFFB93426),
    onDanger: Color(0xFFFFFFFF),
    shadow: Color(0x26062B37),
    scrim: Color(0xA1001C29),
    blockedFaceOpacity: .57,
  );

  static const dark = JwColors(
    bgTop: Color(0xFF17464A),
    bgMid: Color(0xFF17464A),
    bgBottom: Color(0xFF09272F),
    surface: Color(0xFF0E333A),
    panel: Color(0xDC214549),
    panelBorder: Color(0x23AFFCE3),
    panelShadow: Color(0x1A001014),
    sheet: Color(0xFF16383C),
    disc: Color(0x4283D7B9),
    divider: Color(0x30699D97),
    field: Color(0xDC214549),
    fieldBorder: Color(0x6655A091),
    track: Color(0x4087A9A0),
    pressed: Color(0x1F86E3C9),
    ripple: Color(0x1AFFFFFF),
    tileFace: Color(0xFFE3EEE8),
    tileStroke: Color(0xFFFFFFFF),
    tileEdge: Color(0xFF609E94),
    tileBlocked: Color(0xFF678F91),
    tileBlockedStroke: Color(0x55306A70),
    tileBlockedEdge: Color(0xFF375F64),
    tileHot: Color(0xFFFFE7A3),
    tileHotStroke: Color(0xFFE07713),
    tileHotEdge: Color(0xFFE79232),
    accent: Color(0xFF86E3C9),
    onAccent: Color(0xFF073736),
    accentSoft: Color(0xFF2B5F5D),
    switchOn: Color(0xFF079B88),
    star: Color(0xFFE99832),
    textPrimary: Color(0xFFDDFBF2),
    textMuted: Color(0xFFA9CBC4),
    success: Color(0xFF86E3C9),
    warning: Color(0xFFFFCF75),
    danger: Color(0xFFFFA596),
    onDanger: Color(0xFF3C0E07),
    shadow: Color(0x47001014),
    scrim: Color(0xA1001C29),
    blockedFaceOpacity: .78,
  );
}

/// Corner radii: panels and buttons 26, tools 24, sheets 33, fields 16.
class JwRadius {
  static const xs = 6.0, tile = 6.0, sm = 12.0, md = 16.0, lg = 24.0, xl = 26.0, xxl = 33.0, pill = 999.0;
}

/// A solid accent. [jade] is the app's one primary colour; the others are
/// reserved for podium places, player colours and small moments of delight.
/// Resolve against a theme with `jw.fillColor(f)` / `jw.onFill(f)`: the pond
/// at night uses a lighter jade.
class JwFill {
  const JwFill(this.color, this.on, {Color? nightColor, Color? nightOn})
    : nightColor = nightColor ?? color,
      nightOn = nightOn ?? on;

  final Color color, on, nightColor, nightOn;

  static const jade = JwFill(
    Color(0xFF006F70),
    Color(0xFFFFFFFF),
    nightColor: Color(0xFF86E3C9),
    nightOn: Color(0xFF073736),
  );
  static const mint = JwFill(Color(0xFF83D7B9), Color(0xFF07403F));
  static const amber = JwFill(Color(0xFFFFCF75), Color(0xFF153A39));
  static const blossom = JwFill(Color(0xFFFFC4C9), Color(0xFF5A1F2B));
  static const water = JwFill(Color(0xFFCEE4ED), Color(0xFF153A39));
  static const coral = JwFill(Color(0xFFFFB599), Color(0xFF153A39));
  static const all = [jade, mint, amber, blossom, water, coral];

  /// Podium places 1, 2, 3.
  static const podium = [amber, water, coral];

  /// The podium colour of [rank] (1–3; coral below).
  static JwFill forRank(int rank) => podium[(rank - 1).clamp(0, podium.length - 1)];
}

class JwSpace {
  static const s1 = 4.0, s2 = 8.0, s3 = 12.0, s4 = 16.0, s5 = 20.0, s6 = 24.0, s8 = 32.0, s10 = 40.0, s14 = 56.0;
}

class JwMotion {
  static const instant = Duration(milliseconds: 120);
  static const quick = Duration(milliseconds: 180);
  static const base = Duration(milliseconds: 280);
  static const gentle = Duration(milliseconds: 360);
  static const slow = Duration(milliseconds: 600);
  static const lingering = Duration(milliseconds: 900);
  static const easeOutSoft = Cubic(0.2, 0.8, 0.2, 1);
  static const standard = Cubic(0.4, 0, 0.2, 1);
  static const springSoft = Cubic(0.3, 1.3, 0.5, 1);
  static const springPop = Cubic(0.3, 1.6, 0.5, 1);
  static const dropIn = Cubic(0.3, 0.9, 0.4, 1);
  static const exit = Cubic(0.4, 0, 0.5, 1);
  static const travel = Cubic(0.45, 0, 0.25, 1);
  static const linear = Cubic(0, 0, 1, 1);
}

/// Board tile geometry at 1×. Tiles nearly touch (0.6 pt apart); each layer
/// steps up and to the left so stacks read as stacks.
class JwTile {
  static const footprint = Size(32, 39), face = Size(31.4, 38.1);
  static const gap = 0.6, radius = 5.7, faceInset = 4.6, edge = 4.0, layerStep = 4.0, layerShift = 2.0;
  static const liftPlayable = 0.0, liftSelected = 5.0;
}
