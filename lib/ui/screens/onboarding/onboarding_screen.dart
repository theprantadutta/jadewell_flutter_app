import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../platform/analytics/analytics_service.dart';
import '../../../state/platform_providers.dart';
import '../../board/tile/tile_face_spec.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../theme/jw_tablet_scale.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/widgets.dart';
import '../settings/screen_chrome.dart';
import 'onboarding_illustrations.dart';

/// The 42 tile faces (asset, loads in a few ms).
final onboardingFacesProvider = FutureProvider<List<TileFaceSpec>>((ref) => TileFaceSpec.load());

/// How to play: match, free rule, solvable (three lessons). Opened from Settings → How to play; Close or the last page's
/// button goes back.
///
/// No longer part of first run: a new player goes from the splash straight
/// into the starter board, coached in-game (docs/ANALYTICS.md, "First run").
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  static const pageCount = 3;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    unawaited(ref.read(analyticsProvider).log(AnalyticsEvents.howToPlayOpen, {'source': 'settings'}));
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) => setState(() => _page = index);

  void _next() {
    if (_page >= OnboardingScreen.pageCount - 1) {
      _close();
      return;
    }
    final reduce = JwReduceMotion.of(context);
    if (reduce) {
      _pages.jumpToPage(_page + 1);
    } else {
      unawaited(_pages.nextPage(duration: JwMotion.gentle, curve: JwMotion.easeOutSoft));
    }
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    context.canPop() ? context.pop() : context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final haptics = ref.read(hapticsProvider);
    final faces = ref.watch(onboardingFacesProvider).value;
    final last = _page == OnboardingScreen.pageCount - 1;
    Widget lesson(int n, String title, String body, Widget Function(List<TileFaceSpec>) art) => _Lesson(
      tag: l.onboardingStepOf(n, OnboardingScreen.pageCount),
      title: title,
      body: body,
      illustration: faces == null ? null : art(faces),
    );

    return JwPage(
      title: l.settingsHowToPlay,
      backKey: const ValueKey('onboarding-skip'),
      onHaptic: haptics.selection,
      onBack: _close,
      scrollFade: false,
      bottom: Padding(
        padding: EdgeInsets.fromLTRB(22, 4, 22, 18 + MediaQuery.paddingOf(context).bottom),
        child: JwButton.primary(
          key: const ValueKey('onboarding-next'),
          label: last ? l.onboardingDone : l.onboardingNext,
          expand: true,
          onHaptic: last ? haptics.medium : haptics.light,
          onPressed: _next,
        ),
      ),
      child: PageView(
        controller: _pages,
        onPageChanged: _onPageChanged,
        children: [
          lesson(1, l.onboardingMatchTitle, l.onboardingMatchBody, (f) => MatchIllustration(faces: f)),
          lesson(
            2,
            l.onboardingFreeTitle,
            '${l.onboardingFreeBodyLead} ${l.onboardingFreeBodyAnd} ${l.onboardingFreeBodyTail}',
            (f) => FreeRuleIllustration(faces: f),
          ),
          lesson(3, l.onboardingSolvableTitle, l.onboardingSolvableBody, (f) => SolvableIllustration(faces: f)),
        ],
      ),
    );
  }
}

/// One lesson: tiles on the pond, a tag, a big title, a short note and the
/// koi below while there is room.
class _Lesson extends StatelessWidget {
  const _Lesson({required this.tag, required this.title, required this.body, required this.illustration});

  final String tag;
  final String title;
  final String body;
  final Widget? illustration;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return LayoutBuilder(
      builder: (context, box) {
        final roomy = box.maxHeight > 560;
        final tablet = JwTabletScale.isTablet(context);
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 16),
                // Decorative and laid out in a fixed frame: no OS text scaling.
                ExcludeSemantics(
                  child: SizedBox(
                    height: tablet ? 236 : (roomy ? 180 : 142),
                    child: Center(
                      child: FittedBox(
                        fit: tablet ? BoxFit.contain : BoxFit.scaleDown,
                        child: MediaQuery.withNoTextScaling(child: illustration ?? const SizedBox.shrink()),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: roomy ? 28 : 12),
                Semantics(liveRegion: true, child: JwTag(tag)),
                const SizedBox(height: 14),
                Semantics(
                  header: true,
                  child: Text(title, textAlign: TextAlign.center, style: jw.text.h1),
                ),
                const SizedBox(height: 14),
                JwNote(body),
                if (roomy) ...[const SizedBox(height: 12), KoiScene(width: tablet ? 270 : 220)],
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }
}
