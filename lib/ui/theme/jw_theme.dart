import 'package:material_ui/material_ui.dart';

import '../l10n/locale_text.dart';
import 'clay.dart';
import 'jw_fonts.dart';
import 'jw_palette.dart';
import 'jw_tokens.dart';

export 'jw_palette.dart';

/// The Koi Garden type scale, resolved against one theme's colours: Outfit
/// throughout, bold and tightly set for names and numbers, medium for text.
///
/// Every style carries `textPrimary`; use `copyWith(color: …)` for others.
/// The num* styles use tabular figures so changing digits don't jitter.
///
/// UI styles fall back to Noto Sans Arabic for Arabic glyphs. With [tracked]
/// false (the Arabic UI) they carry no letter spacing: Arabic is cursive, and
/// spacing between its glyphs breaks the joins.
@immutable
class JwTextStyles {
  JwTextStyles(JwColors c, {bool tracked = true})
    : display = _ui(48, 51, FontWeight.w700, tracked ? -2 : 0, c.textPrimary),
      h1 = _ui(39, 41, FontWeight.w700, tracked ? -1 : 0, c.textPrimary),
      brand = _ui(31, 33, FontWeight.w700, tracked ? -1 : 0, c.textPrimary),
      h2 = _ui(25, 27, FontWeight.w700, tracked ? -0.7 : 0, c.textPrimary),
      h3 = _ui(21, 25, FontWeight.w700, tracked ? -0.5 : 0, c.textPrimary),
      title = _ui(17, 21, FontWeight.w700, 0, c.textPrimary),
      body = _ui(16, 23, FontWeight.w500, 0, c.textPrimary),
      callout = _ui(14, 18, FontWeight.w500, 0, c.textPrimary),
      button = _ui(18, 22, FontWeight.w700, 0, c.textPrimary),
      caption = _ui(13, 17, FontWeight.w500, 0, c.textMuted),
      eyebrow = _ui(12, 15, FontWeight.w700, tracked ? 1.3 : 0, c.textPrimary),
      numXl = number(62, FontWeight.w500, c.textPrimary, tracking: -3),
      numL = number(23, FontWeight.w700, c.textPrimary),
      numM = number(16, FontWeight.w500, c.textPrimary),
      glyph = const TextStyle(fontFamily: JwFonts.glyph, fontSize: 17, height: 1, fontWeight: FontWeight.w700);

  /// The name of the thing on screen (Lotus, Board cleared).
  final TextStyle display;
  final TextStyle h1;

  /// The wordmark, board names and dialog titles.
  final TextStyle brand;
  final TextStyle h2;
  final TextStyle h3;
  final TextStyle title;
  final TextStyle body;
  final TextStyle callout;
  final TextStyle button;
  final TextStyle caption;

  /// Group label. Render the string upper-cased (`'Feedback'.toUpperCase()`).
  final TextStyle eyebrow;
  final TextStyle numXl;
  final TextStyle numL;
  final TextStyle numM;

  /// Tile glyph (Noto Sans SC 700). Sizes 11 / 12 / 17 per §3.
  final TextStyle glyph;

  static TextStyle _ui(double size, double lh, FontWeight w, double tracking, Color color) => TextStyle(
    fontFamily: JwFonts.ui,
    fontFamilyFallback: const [JwFonts.arabic],
    fontSize: size,
    height: lh / size,
    fontWeight: w,
    letterSpacing: tracking,
    color: color,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Numerals at any size, with tabular figures.
  static TextStyle number(double size, FontWeight weight, Color color, {double tracking = 0}) => TextStyle(
    fontFamily: JwFonts.ui,
    fontSize: size,
    height: 1.15,
    fontWeight: weight,
    letterSpacing: tracking,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
    leadingDistribution: TextLeadingDistribution.even,
  );
}

/// Spacing scale (pt): 4 · 8 · 12 · 16 · 20 · 24 · 32 · 40 · 56 · 72.
@immutable
class JwSpacing {
  const JwSpacing();
  double get s1 => JwSpace.s1;
  double get s2 => JwSpace.s2;
  double get s3 => JwSpace.s3;
  double get s4 => JwSpace.s4;
  double get s5 => JwSpace.s5;
  double get s6 => JwSpace.s6;
  double get s8 => JwSpace.s8;
  double get s10 => JwSpace.s10;
  double get s14 => JwSpace.s14;
  double get s18 => 72;

  /// Side margin for cards.
  double get cardMargin => 16;

  /// Side margin for text blocks and the tray.
  double get textMargin => 22;
}

/// Corner radii (pt).
@immutable
class JwRadii {
  const JwRadii();
  double get xs => JwRadius.xs;
  double get tile => JwRadius.tile;
  double get sm => JwRadius.sm;
  double get md => JwRadius.md;
  double get lg => JwRadius.lg;
  double get xl => JwRadius.xl;
  double get xxl => JwRadius.xxl;
  double get pill => JwRadius.pill;
}

/// Jadewell theme extension: every colour token, the text styles, spacing,
/// radii and surface helpers. Read with `JwTheme.of(context)` or
/// `context.jw`.
@immutable
class JwTheme extends ThemeExtension<JwTheme> {
  JwTheme._(this.brightness, this.colors, {bool tracked = true}) : text = JwTextStyles(colors, tracked: tracked);

  static final JwTheme light = JwTheme._(Brightness.light, JwColors.light);
  static final JwTheme dark = JwTheme._(Brightness.dark, JwColors.dark);

  /// The Arabic UI's themes: same colours, text without letter spacing.
  static final JwTheme lightCursive = JwTheme._(Brightness.light, JwColors.light, tracked: false);
  static final JwTheme darkCursive = JwTheme._(Brightness.dark, JwColors.dark, tracked: false);

  /// The theme for [b]; [cursive] for a cursive script (Arabic).
  static JwTheme forBrightness(Brightness b, {bool cursive = false}) =>
      cursive ? (b == Brightness.dark ? darkCursive : lightCursive) : (b == Brightness.dark ? dark : light);

  /// Whether text in [locale] is a joined script that must not be tracked:
  /// Arabic, and Bengali and Hindi with their connecting headline.
  static bool isCursive(Locale? locale) => isJoinedScript(locale?.languageCode);

  /// The nearest [JwTheme]; falls back to the light theme.
  static JwTheme of(BuildContext context) => Theme.of(context).extension<JwTheme>() ?? light;

  final Brightness brightness;
  final JwColors colors;
  final JwTextStyles text;
  final JwSpacing space = const JwSpacing();
  final JwRadii radius = const JwRadii();

  bool get isDark => brightness == Brightness.dark;

  // Colour tokens.
  Color get bgTop => colors.bgTop;
  Color get bgMid => colors.bgMid;
  Color get bgBottom => colors.bgBottom;
  Color get surface => colors.surface;
  Color get panel => colors.panel;
  Color get panelBorder => colors.panelBorder;
  Color get sheet => colors.sheet;
  Color get disc => colors.disc;
  Color get divider => colors.divider;
  Color get field => colors.field;
  Color get fieldBorder => colors.fieldBorder;
  Color get track => colors.track;
  Color get pressed => colors.pressed;
  Color get tileFace => colors.tileFace;
  Color get tileEdge => colors.tileEdge;
  Color get tileHot => colors.tileHot;
  Color get tileHotEdge => colors.tileHotEdge;
  Color get accent => colors.accent;
  Color get onAccent => colors.onAccent;
  Color get accentSoft => colors.accentSoft;
  Color get switchOn => colors.switchOn;
  Color get star => colors.star;
  Color get textPrimary => colors.textPrimary;
  Color get textMuted => colors.textMuted;
  Color get success => colors.success;
  Color get warning => colors.warning;
  Color get danger => colors.danger;
  Color get onDanger => colors.onDanger;
  Color get shadow => colors.shadow;
  Color get scrim => colors.scrim;
  double get blockedFaceOpacity => colors.blockedFaceOpacity;

  /// The artwork's colours for this theme.
  KoiInks get koi => isDark ? KoiInks.dark : KoiInks.day;

  /// [fill] and the ink that sits on it, in this theme.
  Color fillColor(JwFill fill) => isDark ? fill.nightColor : fill.color;
  Color onFill(JwFill fill) => isDark ? fill.nightOn : fill.on;

  /// A surface at [level] in this theme.
  ClayDecoration clay(
    ClayLevel level, {
    double radius = JwRadius.pill,
    Color? color,
    Gradient? gradient,
    List<ClayShadow> extraShadows = const [],
  }) => ClayDecoration(
    level: level,
    colors: colors,
    radius: radius,
    color: color,
    gradient: gradient,
    extraShadows: extraShadows,
  );

  /// The floating panel most content sits on.
  ClayDecoration panelBox({double radius = JwRadius.xl}) => clay(ClayLevel.raised, radius: radius);

  /// A solid [fill] surface.
  ClayDecoration solid(JwFill fill, {double radius = JwRadius.xl}) =>
      clay(ClayLevel.flat, color: fillColor(fill), radius: radius);

  @override
  JwTheme copyWith() => this;

  /// Themes snap rather than interpolate: clay pictures are cached per theme
  /// and an interpolated palette would record a new set every frame.
  @override
  JwTheme lerp(covariant JwTheme? other, double t) => other == null || t < 0.5 ? this : other;
}

extension JwThemeContext on BuildContext {
  /// Shorthand for [JwTheme.of].
  JwTheme get jw => JwTheme.of(this);
}

/// The app [ThemeData] for [brightness], with [JwTheme] attached, bundled
/// fonts and no ink splashes (surfaces press instead). [cursive] drops letter
/// spacing for joined scripts ([JwTheme.isCursive]).
ThemeData buildJwThemeData(Brightness brightness, {bool cursive = false}) {
  final jw = JwTheme.forBrightness(brightness, cursive: cursive);
  final c = jw.colors;
  final t = jw.text;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.accentSoft,
    onSecondary: c.textPrimary,
    tertiary: c.switchOn,
    onTertiary: JwBase.white,
    error: c.danger,
    onError: c.onDanger,
    surface: c.surface,
    onSurface: c.textPrimary,
    onSurfaceVariant: c.textMuted,
    surfaceContainerHighest: c.sheet,
    outline: c.textMuted,
    shadow: c.shadow,
    scrim: c.scrim,
  );
  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: JwFonts.ui,
    fontFamilyFallback: const [JwFonts.arabic],
    scaffoldBackgroundColor: c.surface,
    canvasColor: c.surface,
    splashFactory: NoSplash.splashFactory,
    splashColor: JwBase.transparent,
    highlightColor: JwBase.transparent,
    hoverColor: JwBase.transparent,
    textTheme: TextTheme(
      displayLarge: t.display,
      headlineLarge: t.h1,
      headlineMedium: t.h2,
      headlineSmall: t.h3,
      titleLarge: t.title,
      titleMedium: t.title,
      titleSmall: t.callout,
      bodyLarge: t.body,
      bodyMedium: t.body,
      bodySmall: t.caption,
      labelLarge: t.button,
      labelMedium: t.callout,
      labelSmall: t.eyebrow,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accent,
      selectionColor: c.accentSoft,
      selectionHandleColor: c.accent,
    ),
    extensions: [jw],
  );
}
