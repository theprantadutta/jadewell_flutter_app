import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../engine/engine.dart' show kFreeHintsPerBoard, kFreeShufflesPerBoard;
import '../../../platform/analytics/analytics_service.dart';
import '../../../state/data_providers.dart';
import '../../../state/game/game_providers.dart';
import '../../../state/platform_providers.dart';
import '../../art/koi_art.dart';
import '../../board/board_view.dart';
import '../../board/tile/tile_face_spec.dart';
import '../../board/tile/tile_widget.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../theme/jw_tablet_scale.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/fit_middle.dart';
import '../../widgets/widgets.dart';
import '../settings/screen_chrome.dart';
import 'practice_game.dart';

/// The 42 tile faces (asset, loads in a few ms).
final onboardingFacesProvider = FutureProvider<List<TileFaceSpec>>((ref) => TileFaceSpec.load());

/// How to play: four short lessons on real tiles ([TutorialLesson]).
///
/// First run ([firstBoard] set): the splash opens it once, and finishing,
/// skipping or backing out all lead to the starter board. Settings → How to
/// play replays it and returns there. docs/ANALYTICS.md, "First run".
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.firstBoard});

  /// The starter board to open afterwards; null when replayed from Settings.
  final String? firstBoard;

  static final int pageCount = TutorialLesson.values.length;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _page = 0;

  /// The furthest lesson shown so far.
  int _seen = -1;
  final Set<TutorialLesson> _done = {};
  bool _closing = false;

  bool get _firstRun => widget.firstBoard != null;
  bool get _last => _page == OnboardingScreen.pageCount - 1;

  @override
  void initState() {
    super.initState();
    if (_firstRun) {
      unawaited(_saveShown());
    } else {
      unawaited(ref.read(analyticsProvider).log(AnalyticsEvents.howToPlayOpen, {'source': 'settings'}));
    }
    _logStep();
  }

  /// Saved as soon as the tutorial is on screen, so it is never forced twice,
  /// not even when the app is closed halfway through.
  Future<void> _saveShown() async {
    final crash = ref.read(crashReporterProvider);
    final settings = ref.read(settingsProvider.notifier);
    // After the first frame: a provider can't change while the tree builds.
    await Future<void>.delayed(Duration.zero);
    try {
      await settings.change((s) => s.copyWith(onboardingDone: true));
    } catch (e, st) {
      debugPrint('tutorial: could not save onboardingDone: $e');
      crash.recordNonFatal(e, st, reason: 'tutorial_save_onboarding');
    }
  }

  void _logStep() {
    if (_page <= _seen) return;
    _seen = _page;
    if (!_firstRun) return;
    unawaited(ref.read(analyticsProvider).log(AnalyticsEvents.onboardingStep, {'flow': 'tutorial', 'step': _page + 1}));
  }

  void _next() {
    if (_last) {
      _leave(skipped: false);
    } else {
      _show(_page + 1);
    }
  }

  void _back() => _page == 0 ? _leave(skipped: true) : _show(_page - 1);

  void _show(int page) {
    setState(() => _page = page);
    _logStep();
  }

  void _leave({required bool skipped}) {
    if (_closing) return;
    _closing = true;
    final board = widget.firstBoard;
    if (board == null) {
      context.canPop() ? context.pop() : context.go(AppRoutes.home);
      return;
    }
    unawaited(
      ref.read(analyticsProvider).log(AnalyticsEvents.onboardingComplete, {
        'flow': 'tutorial',
        'step': _page + 1,
        'skipped': skipped,
      }),
    );
    if (!skipped) ref.read(tutorialFinishedProvider.notifier).finish();
    context.go(AppRoutes.game(board));
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the settings stream listened (Riverpod pauses unlistened providers).
    ref.watch(settingsProvider);
    final l = AppLocalizations.of(context);
    final haptics = ref.read(hapticsProvider);
    final faces = ref.watch(onboardingFacesProvider);
    final lesson = TutorialLesson.values[_page];
    // Without tiles there is nothing to tap: never hold the player here.
    final ready = lesson == TutorialLesson.help || _done.contains(lesson) || faces.hasError;
    final reduce = JwReduceMotion.of(context);

    // JwPage already routes system Back to onBack; this only keeps the page
    // open while there is an earlier lesson to go back to.
    return PopScope(
      canPop: _page == 0,
      child: JwPage(
        title: l.settingsHowToPlay,
        backKey: const ValueKey('onboarding-back'),
        onHaptic: haptics.selection,
        onBack: _back,
        scrollFade: false,
        trailing: _firstRun
            ? JwLink(
                key: const ValueKey('onboarding-skip'),
                label: l.clearedHeadStartSkip,
                onPressed: () => _leave(skipped: true),
              )
            : JwIconButton(
                key: const ValueKey('onboarding-close'),
                icon: JwIcons.x,
                semanticLabel: MaterialLocalizations.of(context).closeButtonTooltip,
                onHaptic: haptics.selection,
                onPressed: () => _leave(skipped: true),
              ),
        bottom: Padding(
          padding: EdgeInsets.fromLTRB(22, 4, 22, 18 + MediaQuery.paddingOf(context).bottom),
          child: JwPulse(
            on: ready,
            child: JwButton.primary(
              key: const ValueKey('onboarding-next'),
              label: !_last ? l.onboardingNext : (_firstRun ? l.homePlayFirstBoard : l.onboardingDone),
              expand: true,
              onHaptic: _last ? haptics.medium : haptics.light,
              onPressed: ready ? _next : null,
            ),
          ),
        ),
        // Motion: the next lesson fades in over the last (280 ms); reduce
        // motion: the same, quicker. Nothing slides.
        child: AnimatedSwitcher(
          duration: reduce ? JwMotion.instant : JwMotion.base,
          layoutBuilder: (current, previous) => Stack(
            fit: StackFit.expand,
            children: [
              for (final p in [...previous, ?current])
                IgnorePointer(
                  key: p.key,
                  ignoring: p != current,
                  child: ExcludeSemantics(excluding: p != current, child: p),
                ),
            ],
          ),
          child: _Lesson(
            key: ValueKey(lesson),
            lesson: lesson,
            faces: faces.value,
            onDone: () => setState(() => _done.add(lesson)),
          ),
        ),
      ),
    );
  }
}

/// One lesson: what to know, the practice board, and a line that answers the
/// player's taps.
class _Lesson extends ConsumerStatefulWidget {
  const _Lesson({super.key, required this.lesson, required this.faces, required this.onDone});

  final TutorialLesson lesson;
  final List<TileFaceSpec>? faces;
  final VoidCallback onDone;

  @override
  ConsumerState<_Lesson> createState() => _LessonState();
}

class _LessonState extends ConsumerState<_Lesson> {
  late final PracticeGame _game = PracticeGame(
    widget.lesson,
    audio: ref.read(audioProvider),
    haptics: ref.read(hapticsProvider),
  )..addListener(_changed);
  bool _told = false;

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (_game.done && !_told) {
      _told = true;
      widget.onDone();
    }
  }

  @override
  void dispose() {
    _game.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final lesson = widget.lesson;
    final help = lesson == TutorialLesson.help;
    final (title, body) = switch (lesson) {
      TutorialLesson.match => (l.onboardingMatchTitle, l.onboardingMatchBody),
      TutorialLesson.free => (
        l.onboardingFreeTitle,
        '${l.onboardingFreeBodyLead} ${l.onboardingFreeBodyAnd} ${l.onboardingFreeBodyTail}',
      ),
      TutorialLesson.bonus => (l.onboardingBonusTitle, l.onboardingBonusBody),
      TutorialLesson.help => (l.onboardingHelpTitle, null),
    };
    return LayoutBuilder(
      builder: (context, box) {
        final gap = box.maxHeight > 560 ? 14.0 : 8.0;
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: FitMiddle(
            height: box.maxHeight,
            minMiddle: (help ? 84 : 158) + _statusHeight(context),
            top: Column(
              children: [
                SizedBox(height: gap),
                JwTag(l.onboardingStepOf(lesson.index + 1, OnboardingScreen.pageCount)),
                const SizedBox(height: 6),
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(title, textAlign: TextAlign.center, style: jw.text.brand),
                ),
                if (body != null) ...[const SizedBox(height: 8), JwNote(body)],
              ],
            ),
            middle: _pond(context, l, help: help),
            bottom: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: gap),
                if (help) ...[_tools(context, l), SizedBox(height: gap)],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _board(BuildContext context, {required bool help}) {
    final faces = widget.faces;
    if (faces == null) return const SizedBox.expand();
    final cue = _game.cue;
    // Like the game: the board is geometry and never mirrors.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: BoardView(
        game: _game.game,
        faces: faces,
        events: _game.events,
        dealId: _game.dealId,
        hint: _game.hint ?? cue,
        tapCue: switch (cue) {
          (final a, final b) => _game.game.selected == a ? b : a,
          null => null,
        },
        faceSize: TileFaceSize.large,
        padding: 8,
        onTileTap: _game.tap,
        onClearWaveDone: help ? _game.dealAgain : null,
      ),
    );
  }

  /// The board with its line right under it, and the koi below where a tall
  /// screen has room for them too.
  Widget _pond(BuildContext context, AppLocalizations l, {required bool help}) => LayoutBuilder(
    builder: (context, box) {
      final tablet = JwTabletScale.isTablet(context);
      final koi = math.min(box.maxWidth, tablet ? 270.0 : 210.0);
      final koiHeight = koi * KoiArt.scene.height / KoiArt.scene.width;
      final room = box.maxHeight - _statusHeight(context) - koiHeight - (tablet ? 240 : 190);
      return Column(
        children: [
          Expanded(child: _board(context, help: help)),
          _status(context, l),
          if (!help && room >= 0) KoiScene(width: koi),
        ],
      );
    },
  );

  double _statusHeight(BuildContext context) => math.max(44, MediaQuery.textScalerOf(context).scale(44));

  /// The one line under the board. Its height never changes, so the tiles
  /// stay put when it does.
  Widget _status(BuildContext context, AppLocalizations l) {
    final (icon, text) = switch (_game.blocked) {
      BlockedWhy.covered => (JwIcons.lock, l.onboardingCovered),
      BlockedWhy.closedIn => (JwIcons.lock, l.onboardingClosedIn),
      null when widget.lesson == TutorialLesson.help => (JwIcons.hint, l.onboardingHelpTry),
      null when _game.done => (JwIcons.check, l.onboardingWellDone),
      null => (JwIcons.hint, l.gameCoachTip),
    };
    return SizedBox(
      height: _statusHeight(context),
      child: Center(
        child: AnimatedSwitcher(
          duration: JwReduceMotion.of(context) ? JwMotion.instant : JwMotion.quick,
          child: FittedBox(
            key: ValueKey(text),
            fit: BoxFit.scaleDown,
            child: JwToast(message: text, icon: icon),
          ),
        ),
      ),
    );
  }

  /// The board's three helpers with their own icons; tapping one uses it on
  /// the practice tiles.
  Widget _tools(BuildContext context, AppLocalizations l) {
    final jw = context.jw;
    final haptic = ref.read(hapticsProvider).selection;
    return JwListGroup(
      children: [
        JwListRow(
          key: const ValueKey('onboarding-hint'),
          icon: JwIcons.hint,
          title: l.gameToolHint,
          subtitle: l.onboardingHelpHint(kFreeHintsPerBoard),
          onHaptic: haptic,
          onTap: _game.useHint,
        ),
        JwListRow(
          key: const ValueKey('onboarding-undo'),
          icon: JwIcons.undo,
          title: l.gameToolUndo,
          subtitle: l.onboardingHelpUndo,
          onHaptic: haptic,
          onTap: () {
            if (_game.canUndo) _game.undo();
          },
        ),
        JwListRow(
          key: const ValueKey('onboarding-shuffle'),
          icon: JwIcons.shuffle,
          title: l.gameToolShuffle,
          subtitle: l.onboardingHelpShuffle(kFreeShufflesPerBoard),
          onHaptic: haptic,
          onTap: _game.shuffle,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(l.onboardingHelpMore, style: jw.text.callout.copyWith(color: jw.textMuted)),
        ),
      ],
    );
  }
}
