import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/settings.dart';
import '../../../platform/analytics/analytics_service.dart';
import '../../../state/data_providers.dart';
import '../../../state/platform_providers.dart';
import '../../art/koi_art.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/locale_text.dart';
import '../../router.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/reduce_motion.dart';

/// Splash (Koi-Garden-Screens/16-splash-*.png). The first frame is the still
/// pose the native splash fades out over (Android `KoiScene.kt`, iOS
/// `KoiSplashView.swift`): the pond, the blossom, the wordmark and the two
/// koi, laid out by [SplashLayout]. Flutter then adds the subtitle and the
/// loading bar, and hands over to home, or on first run straight into the
/// starter board (play first: the board coaches the first move, and the old
/// onboarding pages live on as Settings → How to play).
///
/// Never waits on the network: the only waits are the local settings and
/// catalogue reads, each capped at [settingsTimeout].
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  /// Subtitle and bar fade in (0–320 ms) while the bar runs to [loadingFill].
  static const total = Duration(milliseconds: 520);

  /// The bar's last stretch, once everything is read.
  static const finish = Duration(milliseconds: 180);

  /// Where the bar waits for the reads.
  static const loadingFill = 0.59;
  static const settingsTimeout = Duration(seconds: 2);

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> with TickerProviderStateMixin {
  static bool _appOpenLogged = false;

  late final AnimationController _ctrl = AnimationController(vsync: this, duration: SplashScreen.total);
  late final AnimationController _done = AnimationController(vsync: this, duration: SplashScreen.finish);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!_appOpenLogged) {
      _appOpenLogged = true;
      unawaited(ref.read(analyticsProvider).log(AnalyticsEvents.appOpen));
    }
    unawaited(_run(JwReduceMotion.of(context)));
  }

  Future<void> _run(bool reduce) async {
    final crash = ref.read(crashReporterProvider);
    final settingsFuture = ref
        .read(settingsProvider.future)
        .timeout(
          SplashScreen.settingsTimeout,
          onTimeout: () {
            crash.log('splash: settings timed out, using defaults');
            return const AppSettings();
          },
        )
        .catchError((Object e, StackTrace st) {
          crash.recordNonFatal(e, st, reason: 'splash_settings');
          return const AppSettings();
        });
    if (reduce) {
      _ctrl.value = 1;
    } else {
      await _ctrl.forward().orCancel.catchError((Object _) {});
    }
    final settings = await settingsFuture;
    if (!mounted) return;
    final starter = settings.onboardingDone ? null : await _starterLayoutId();
    if (!mounted) return;
    if (reduce) {
      _done.value = 1;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    } else {
      await _done.forward().orCancel.catchError((Object _) {});
    }
    if (!mounted) return;
    if (starter == null) {
      context.go(AppRoutes.home);
      return;
    }
    // First run is done once the player reaches the first board: leaving it
    // unfinished goes home like any board, and the next launch goes home too.
    unawaited(
      ref.read(analyticsProvider).log(AnalyticsEvents.onboardingComplete, {
        'flow': 'play_first',
        'skipped': false,
        'step': 0,
      }),
    );
    unawaited(
      ref.read(settingsProvider.notifier).change((s) => s.copyWith(onboardingDone: true)).catchError((
        Object e,
        StackTrace st,
      ) {
        debugPrint('splash: could not save onboardingDone: $e');
        crash.recordNonFatal(e, st, reason: 'splash_save_onboarding');
      }),
    );
    context.go(AppRoutes.game(starter));
  }

  /// The catalogue's starter board, or null (home) if it can't be read.
  Future<String?> _starterLayoutId() async {
    try {
      final catalogue = await ref.read(catalogueProvider.future).timeout(SplashScreen.settingsTimeout);
      return catalogue.starterLayout?.id;
    } catch (e, st) {
      debugPrint('splash: starter board unavailable: $e');
      ref.read(crashReporterProvider).recordNonFatal(e, st, reason: 'splash_starter_board');
      return null;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _done.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the settings stream listened (Riverpod pauses unlistened providers).
    ref.watch(settingsProvider);
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final at = SplashLayout(MediaQuery.sizeOf(context));
    final unit = at.unit;
    final word = jw.text.display.copyWith(
      fontSize: 48 * unit,
      height: 1,
      letterSpacing: SplashLayout.wordTracking * unit,
      fontWeight: FontWeight.w700,
    );
    final subtitle = jw.text.eyebrow.copyWith(
      fontSize: 12 * unit,
      height: 1.25,
      letterSpacing: trackingFor(context, 1.3 * unit),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: jw.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Material(
        color: jw.surface,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const PondBackground(decor: PondDecor.water),
            Positioned(
              left: at.x(0),
              top: at.y(SplashLayout.artTop),
              child: KoiScene(width: KoiArt.scene.width * unit),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: RepaintBoundary(child: CustomPaint(painter: _SplashBloomPainter(at))),
                ),
              ),
            ),
            // The wordmark is part of the drawing (the native splash paints
            // the same one), so it ignores the text size setting.
            Positioned(
              left: 0,
              right: 0,
              top: at.y(SplashLayout.wordBaseline) - 60 * unit,
              child: Semantics(
                header: true,
                label: '${l.appName}, ${l.splashSubtitle}',
                excludeSemantics: true,
                child: Baseline(
                  baseline: 60 * unit,
                  baselineType: TextBaseline.alphabetic,
                  child: SizedBox(
                    width: double.infinity,
                    child: Text(
                      l.appName,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      textScaler: TextScaler.noScaling,
                      style: word,
                    ),
                  ),
                ),
              ),
            ),
            // First: the subtitle fades in, the loading bar 60 ms behind it.
            // Driver: time to [SplashScreen.loadingFill], then the settings
            // and catalogue reads. Ending: the bar fills and the route changes.
            Positioned(
              left: 24,
              right: 24,
              top: at.y(SplashLayout.subtitleBaseline) - 20 * unit,
              child: ExcludeSemantics(
                child: FadeTransition(
                  opacity: _ctrl.drive(CurveTween(curve: const Interval(0, 0.6, curve: JwMotion.easeOutSoft))),
                  child: Baseline(
                    baseline: 20 * unit,
                    baselineType: TextBaseline.alphabetic,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              upperCaseFor(context, l.splashSubtitle),
                              maxLines: 1,
                              textScaler: TextScaler.noScaling,
                              style: subtitle,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: at.x(195 - 66),
              top: at.y(SplashLayout.barTop),
              width: 132 * unit,
              height: 6 * unit,
              child: ExcludeSemantics(
                child: FadeTransition(
                  opacity: _ctrl.drive(CurveTween(curve: const Interval(0.12, 0.72, curve: JwMotion.easeOutSoft))),
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _BarPainter(
                        progress: Listenable.merge([_ctrl, _done]),
                        fill: () {
                          const wait = SplashScreen.loadingFill;
                          final first = JwMotion.standard.transform(_ctrl.value) * wait;
                          return first + (1 - wait) * JwMotion.standard.transform(_done.value);
                        },
                        color: jw.accent,
                        track: jw.track,
                        rtl: Directionality.of(context) == TextDirection.rtl,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where everything sits: the design's 390 × 824 canvas, scaled to fit the
/// window with its middle kept at the same share of the height.
///
/// `KoiScene.kt` and `KoiSplashView.swift` use the same numbers; change all
/// three together or the hand-off jumps.
@immutable
class SplashLayout {
  SplashLayout(this.size) : unit = math.min(size.width / 390, size.height / 824);

  final Size size;

  /// Logical pixels per design unit.
  final double unit;

  static const double _middle = 436.5;
  static const double bloomY = 229;
  static const double bloomScale = 66 / 78;
  static const double wordBaseline = 321;
  static const double wordTracking = -2;

  static const double subtitleBaseline = 351;
  static const double artTop = 385;
  static const double barTop = 671;

  double x(double u) => size.width / 2 + (u - 195) * unit;
  double y(double u) => size.height * _middle / 824 + (u - _middle) * unit;
}

/// The blossom above the wordmark. It is the launch icon, so it keeps its
/// daylight colours at night.
class _SplashBloomPainter extends CustomPainter {
  _SplashBloomPainter(this.at);

  final SplashLayout at;

  @override
  void paint(Canvas canvas, Size size) => KoiArt.bloom(
    canvas,
    Offset(at.x(195), at.y(SplashLayout.bloomY)),
    SplashLayout.bloomScale * at.unit,
    KoiInks.day,
  );

  @override
  bool shouldRepaint(_SplashBloomPainter old) => old.at.size != at.size;
}

/// The loading bar: a pill track with a flat-ended fill, as in the design.
class _BarPainter extends CustomPainter {
  _BarPainter({required this.progress, required this.fill, required this.color, required this.track, required this.rtl})
    : super(repaint: progress);

  final Listenable progress;
  final ValueGetter<double> fill;
  final Color color, track;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * fill().clamp(0.0, 1.0);
    canvas
      ..clipRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2)))
      ..drawRect(Offset.zero & size, Paint()..color = track)
      ..drawRect(Rect.fromLTWH(rtl ? size.width - w : 0, 0, w, size.height), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.color != color || old.track != track || old.rtl != rtl;
}
