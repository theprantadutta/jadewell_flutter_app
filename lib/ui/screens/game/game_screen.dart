import 'dart:async';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/settings.dart';
import '../../../engine/engine.dart';
import '../../../platform/ads/ad_service.dart' show RewardResult;
import '../../../state/data_providers.dart';
import '../../../state/entitlement_providers.dart' show plusPriceProvider;
import '../../../state/game/game_controller.dart';
import '../../../state/game/game_launch.dart';
import '../../../state/game/game_view_state.dart';
import '../../../state/platform_providers.dart';
import '../../board/board_view.dart';
import '../../board/tile/tile_face_spec.dart';
import '../../board/tile/tile_widget.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/ad_tap_guard.dart';
import '../../widgets/reward_toast.dart';
import '../../widgets/widgets.dart';
import '../cleared/cleared_screen.dart' show kClearedHandoffMs;
import '../home/layout_labels.dart' show LayoutLabels;
import 'game_modals.dart';
import 'game_widgets.dart';

/// Game board: header, counter strip, the board, the three tools, and the
/// pause, no-moves, shuffle, leave and rewarded-offer dialogs.
class GameScreen extends ConsumerStatefulWidget {
  const GameScreen({super.key, required this.layoutId, this.daily = false});

  final String layoutId;

  /// Today's daily board (seed from the daily, ranked first clear).
  final bool daily;

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen> {
  late final GameLaunch _launch = widget.daily ? const GameLaunch.daily() : GameLaunch.layout(widget.layoutId);
  late final GameController _controller;
  List<TileFaceSpec>? _faces;
  StreamSubscription<GameEvent>? _sub;
  bool _modalOpen = false;
  bool _leaving = false;
  bool _handoffReady = false;
  final List<Timer> _timers = [];

  NotifierProviderFamilyRef get _provider => gameControllerProvider(_launch);
  GameViewState get _state => ref.read(_provider);

  @override
  void initState() {
    super.initState();
    _controller = ref.read(_provider.notifier);
    _sub = _controller.events.listen(_onEvent);
    // Reopened while the last visit was still closing: the board it left
    // paused is the one shown.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_modalOpen && _state.paused) _resume();
    });
    unawaited(
      TileFaceSpec.load().then((faces) {
        if (mounted) setState(() => _faces = faces);
      }),
    );
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    for (final t in _timers) {
      t.cancel();
    }
    _controller.release();
    super.dispose();
  }

  void _after(Duration d, VoidCallback f) {
    late Timer t;
    t = Timer(d, () {
      _timers.remove(t);
      if (mounted) f();
    });
    _timers.add(t);
  }

  // --------------------------------------------------------------- events

  void _onEvent(GameEvent e) {
    switch (e) {
      case Deadlock():
        // Let the match exit play before the sheet rises.
        _after(const Duration(milliseconds: 650), _offerWayOut);
      case Cleared():
        final reduce = JwReduceMotion.of(context);
        // Last pair exit (800 ms) → t0; hand over to the cleared screen a
        // little into the beat sheet (it continues from the same t).
        final handoff = reduce ? const Duration(milliseconds: 350) : Duration(milliseconds: 800 + kClearedHandoffMs);
        _after(handoff, () {
          _handoffReady = true;
          _maybeShowCleared();
        });
      default:
        break;
    }
  }

  /// "No moves" when the board is stuck and nothing else is on screen.
  void _offerWayOut() {
    final s = _state;
    if (s.deadlocked && !s.paused && !_modalOpen && !_leaving) unawaited(_showNoMoves(source: 'auto'));
  }

  /// Resumes the board; the "No moves" sheet that a pause held back follows.
  void _resume() {
    _controller.resume();
    if (_state.deadlocked) _after(const Duration(milliseconds: 300), _offerWayOut);
  }

  void _maybeShowCleared() {
    final result = _state.result;
    if (!_handoffReady || result == null || _leaving) return;
    _leaving = true;
    context.go(AppRoutes.cleared(result.layoutId));
  }

  /// Raises toasts clear of the Hint / Undo / Shuffle buttons.
  static const _toastLift = 108.0;

  void _showToast(String message, {String icon = JwIcons.info}) =>
      showJwToast(context, message, icon: icon, lift: _toastLift);

  /// Why an offer gave nothing (limit, offline, no video, closed early).
  void _explain(RewardResult result) => showRewardToast(
    context,
    result,
    notApplied: AppLocalizations.of(context).gameShuffleFailed,
    lift: _toastLift,
  );

  // -------------------------------------------------------------- actions

  Future<T?> _modal<T>(Widget Function(BuildContext) builder, {bool dismissible = true}) async {
    _modalOpen = _controller.dialogOpen = true;
    try {
      return await showJwModal<T>(context, builder: builder, dismissible: dismissible);
    } finally {
      _modalOpen = _controller.dialogOpen = false;
    }
  }

  bool _secondChanceChecked = false;

  /// Offers "Second chance" once, after the board-entry animation settles.
  void _maybeOfferSecondChance() {
    if (_secondChanceChecked) return;
    _secondChanceChecked = true;
    Future<void>.delayed(const Duration(milliseconds: 2200), () async {
      if (!mounted || _modalOpen || _leaving || !_controller.canOfferSecondChance) return;
      _controller
        ..markSecondChanceOffered()
        ..logRewardOffer('second_chance', 'shown');
      final l = AppLocalizations.of(context);
      final plus = _controller.plus;
      final watch = _controller.watchSecondChance;
      final result = await _modal<RewardResult>(
        (ctx) => plus
            // Plus: the same offer as a free perk, no countdown, no video.
            ? RewardOfferSheet(
                title: l.gameSecondChanceTitle,
                body: l.gameSecondChancePlusBody,
                icon: JwIcons.sparkle,
                plusLabel: l.rewardPlusTake,
                watch: watch,
              )
            : RewardedIntroSheet(
                title: l.gameSecondChanceTitle,
                body: l.gameSecondChanceBody,
                icon: JwIcons.sparkle,
                watch: watch,
              ),
      );
      _controller.logRewardOffer(
        'second_chance',
        switch (result) {
          null => 'declined',
          RewardResult.earned => plus ? 'plus' : 'accepted',
          _ => 'unavailable',
        },
      );
      if (result == null || !mounted) return;
      result.granted ? _showToast(l.gameSecondChanceGranted, icon: JwIcons.sparkle) : _explain(result);
    });
  }

  Future<void> _showPause() async {
    final s = _state;
    if (s.phase != GamePhase.playing || _modalOpen || _leaving) return;
    _controller.pause(s.pauseReason ?? PauseReason.user);
    final l = AppLocalizations.of(context);
    final chapter = s.isDaily ? l.gameDailyChapter : LayoutLabels.name(l, s.info?.chapterId ?? '', s.chapterName);
    final action = await _modal<PauseAction>(
      (_) => PausedCard(
        time: formatClock(_controller.elapsedMs),
        meta: l.gamePausedMeta(
          s.info == null ? s.layoutName : LayoutLabels.layoutName(l, s.info!),
          chapter,
          s.tilesLeft,
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case PauseAction.restart:
        await _controller.restart();
      case PauseAction.settings:
        await context.push(AppRoutes.settings);
        if (mounted) await _showPause();
      case PauseAction.quit:
        await _quit();
      case PauseAction.resume || null:
        _resume();
    }
  }

  Future<void> _onBack() async {
    if (_leaving || _modalOpen) return;
    final s = _state;
    if (s.phase != GamePhase.playing) {
      if (s.phase != GamePhase.cleared) await _quit();
      return;
    }
    _controller.pause();
    final leave = await _modal<bool>((_) => QuitDialog(daily: widget.daily));
    if (!mounted) return;
    if (leave ?? false) {
      await _quit();
    } else {
      _resume();
    }
  }

  Future<void> _quit() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    await _controller.quit();
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  void _onHint() {
    switch (_controller.useHint()) {
      case HintAvailability.noMoves:
        // No pair to point at: no hint_used; the sheet logs no_moves_choice.
        unawaited(_showNoMoves(source: 'hint'));
      case HintAvailability.needsReward:
        if (_limitReached('hint')) return;
        final l = AppLocalizations.of(context);
        final plus = _controller.plus;
        unawaited(
          _offerReward(
            'hint',
            l.gameRewardHintTitle,
            plus ? l.gameRewardPlusHintBody : l.gameRewardHintBody,
            _controller.watchAdForHint,
            icon: JwIcons.hint,
            plusLabel: plus ? l.gameRewardPlusHint : null,
          ),
        );
      case HintAvailability.free || HintAvailability.none:
        break;
    }
  }

  Future<void> _onShuffle() async {
    final s = _state;
    if (s.phase != GamePhase.playing || s.paused) return;
    final l = AppLocalizations.of(context);
    switch (s.shuffleAvailability) {
      case ShuffleAvailability.deadlockFree:
        await _showNoMoves(source: 'shuffle');
      case ShuffleAvailability.free:
        final ok = await _modal<bool>(
          (_) => ShuffleConfirmDialog(tilesLeft: s.tilesLeft, freeLeft: s.freeShufflesLeft),
        );
        if ((ok ?? false) && mounted && !_controller.shuffleWithCredit()) {
          _showToast(l.gameShuffleFailed, icon: JwIcons.shuffle);
        }
      case ShuffleAvailability.needsReward:
        if (_limitReached('shuffle')) return;
        final plus = _controller.plus;
        await _offerReward(
          'shuffle',
          l.gameRewardShuffleTitle,
          plus ? l.gameRewardPlusShuffleBody : l.gameRewardShuffleBody,
          _controller.watchAdForShuffle,
          icon: JwIcons.shuffle,
          plusLabel: plus ? l.gameRewardPlusShuffle : null,
        );
      case ShuffleAvailability.none:
        break;
    }
  }

  /// True (and says so) when this board's or today's extra help is used up:
  /// an offer that cannot be kept is not made.
  bool _limitReached(String kind) {
    final limit = _controller.helpLimit;
    if (limit == null) return false;
    _controller.logRewardOffer(kind, 'limit');
    _explain(limit);
    return true;
  }

  /// The offer for a [kind] (`hint` / `shuffle`) reward: a video, or with
  /// Plus ([plusLabel] set) the same reward without one. The sheet closes
  /// with the [RewardResult] or null (dismissed); each is logged as
  /// `reward_offer` (`plus` when Plus granted it), and anything but a grant
  /// is explained to the player.
  Future<void> _offerReward(
    String kind,
    String title,
    String body,
    Future<RewardResult> Function() watch, {
    String icon = JwIcons.video,
    String? plusLabel,
  }) async {
    final plus = plusLabel != null;
    final canGetPlus = !plus && ref.read(plusPriceProvider) != null;
    var getPlus = false;
    _controller.logRewardOffer(kind, 'shown');
    final result = await _modal<RewardResult>(
      (_) => RewardOfferSheet(
        title: title,
        body: body,
        watch: watch,
        icon: icon,
        plusLabel: plusLabel,
        onGetPlus: canGetPlus ? () => getPlus = true : null,
      ),
    );
    _controller.logRewardOffer(kind, switch (result) {
      null => 'declined',
      RewardResult.earned => plus ? 'plus' : 'accepted',
      _ => 'unavailable',
    });
    if (!mounted) return;
    if (result != null) _explain(result);
    if (getPlus) await _openStore('reward_sheet');
  }

  /// The purchase screen from the board: paused while it is up.
  Future<void> _openStore(String source) async {
    if (_leaving) return;
    _controller.pause();
    await context.push(AppRoutes.storeFrom(source));
    if (mounted) _controller.resume();
  }

  /// [source]: what opened the sheet (`auto` on deadlock, `hint`, `shuffle`).
  Future<void> _showNoMoves({required String source}) async {
    final s = _state;
    if (_modalOpen || s.phase != GamePhase.playing) return;
    final l = AppLocalizations.of(context);
    final action = await _modal<NoMovesAction>((_) => NoMovesSheet(tilesLeft: s.tilesLeft, canUndo: s.canUndo));
    _controller.logNoMovesChoice(action?.name ?? 'dismissed', source: source);
    if (!mounted) return;
    switch (action) {
      case NoMovesAction.shuffle:
        if (!_controller.shuffleFromDeadlock()) _showToast(l.gameShuffleFailed, icon: JwIcons.shuffle);
      case NoMovesAction.undo:
        _controller.undo();
      case NoMovesAction.restart:
        await _controller.restart();
      case null:
        break;
    }
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    ref.listen(_provider.select((s) => s.pauseReason), (prev, next) {
      if (next == PauseReason.background && !_modalOpen) unawaited(_showPause());
    });
    ref.listen(_provider.select((s) => s.result), (prev, next) {
      if (next != null) _maybeShowCleared();
    });
    // Once per screen (guarded); schedules the offer after entry settles.
    if (ref.watch(_provider.select((s) => s.phase == GamePhase.playing && s.resumed))) _maybeOfferSecondChance();
    final jw = context.jw;
    final phase = ref.watch(_provider.select((s) => s.phase));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_onBack());
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: jw.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: Material(
          type: MaterialType.transparency,
          child: ColoredBox(
            color: jw.surface,
            child: PondBackground(
              decor: PondDecor.board,
              child: DefaultTextStyle(
                style: jw.text.body,
                child: SafeArea(
                  // Holds taps for a moment after a rewarded video closes, and
                  // tells the ad service a board is on screen (no app open ad).
                  child: AdTapGuard(
                    boardScreen: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 8),
                        _TopBar(
                          provider: _provider,
                          controller: _controller,
                          onBack: () => unawaited(_onBack()),
                          onPause: () => unawaited(_showPause()),
                        ),
                        const SizedBox(height: 12),
                        _CountersRow(provider: _provider),
                        const SizedBox(height: 4),
                        Expanded(
                          child: phase == GamePhase.failed
                              ? _Failed(onBack: () => unawaited(_quit()))
                              : _BoardArea(provider: _provider, controller: _controller, faces: _faces),
                        ),
                        _Tools(
                          provider: _provider,
                          onHint: _onHint,
                          onUndo: _controller.undo,
                          onShuffle: () => unawaited(_onShuffle()),
                        ),
                        const SizedBox(height: 14),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

typedef NotifierProviderFamilyRef = NotifierProvider<GameController, GameViewState>;

/// A transient message in the counters row with its leading icon.

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.provider, required this.controller, required this.onBack, required this.onPause});

  final NotifierProviderFamilyRef provider;
  final GameController controller;
  final VoidCallback onBack;
  final VoidCallback onPause;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final (name, chapter, daily, running, playing) = ref.watch(
      provider.select(
        (s) => (
          LayoutLabels.name(l, s.info?.id ?? '', s.layoutName),
          LayoutLabels.name(l, s.info?.chapterId ?? '', s.chapterName),
          s.isDaily,
          s.phase == GamePhase.playing && !s.paused && s.busy == null,
          s.phase == GamePhase.playing,
        ),
      ),
    );
    final showTimer = ref.watch(settingsProvider.select((s) => s.value?.showTimer ?? true));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 15),
      child: Row(
        children: [
          JwIconButton(icon: JwIcons.back, size: 46, semanticLabel: l.navBack, onPressed: onBack),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              header: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(fit: BoxFit.scaleDown, child: JwTag(daily ? l.homeDailyPuzzle : chapter)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(name, maxLines: 1, style: jw.text.brand),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          if (showTimer) ...[
            GestureDetector(
              // Debug and profile builds only: long-press the timer to autoplay the
              // solution (QA for full boards and daily verification).
              onLongPress: !kReleaseMode && playing ? () => unawaited(controller.debugAutoplay()) : null,
              child: GameTimerPill(
                elapsedMs: () => controller.elapsedMs,
                running: running,
                onTap: playing ? onPause : null,
                semanticLabel: l.gamePauseSemantics,
              ),
            ),
            const SizedBox(width: 8),
          ],
          JwIconButton(
            icon: JwIcons.pause,
            size: 46,
            semanticLabel: showTimer ? l.gamePausedEyebrow : l.gameTimerHidden,
            onPressed: playing ? onPause : null,
          ),
        ],
      ),
    );
  }
}

class _CountersRow extends ConsumerWidget {
  const _CountersRow({required this.provider});

  final NotifierProviderFamilyRef provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final reduce = JwReduceMotion.of(context);
    final (tiles, pairs, hint, freeHints, combo, phase, paused, coaching) = ref.watch(
      provider.select(
        (s) => (s.tilesLeft, s.pairsOpen, s.hint, s.freeHintsLeft, s.combo, s.phase, s.paused, s.coach != null),
      ),
    );
    final Widget content;
    if (phase == GamePhase.loading || phase == GamePhase.failed) {
      content = const SizedBox(key: ValueKey('empty'), height: 38);
    } else if (hint != null) {
      content = Padding(
        key: const ValueKey('hint'),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: JwToast(
          message: freeHints > 0 ? l.gameHintToast(freeHints) : l.gameHintToastRewarded,
          icon: JwIcons.hint,
        ),
      );
    } else if (coaching && !paused) {
      // First-move coach (starter board, first board ever): one line until
      // the first match; the pair it means glows on the board.
      content = Padding(
        key: const ValueKey('coach'),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: JwToast(message: l.gameCoachTip, icon: JwIcons.hint),
      );
    } else {
      // With the streak the strip can be wider than a phone: shrink it to fit
      // inside the side margins instead of running off-screen.
      content = Padding(
        key: const ValueKey('chips'),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              JwStrip(
                children: [
                  JwReading(
                    icon: JwIcons.tile,
                    value: '$tiles',
                    label: l.gameTilesLabel,
                    valueWidget: RollingText('$tiles', style: JwReading.style(context.jw)),
                  ),
                  JwReading(
                    icon: JwIcons.grid,
                    value: paused ? '–' : '$pairs',
                    label: l.gamePairsOpenLabel(paused ? 0 : pairs),
                    valueWidget: RollingText(paused ? '–' : '$pairs', style: JwReading.style(context.jw)),
                  ),
                ],
              ),
              _ComboChip(combo: combo),
            ],
          ),
        ),
      );
    }
    return AnimatedOpacity(
      opacity: phase == GamePhase.cleared ? 0 : 1,
      duration: reduce ? Duration.zero : const Duration(milliseconds: 500),
      curve: JwMotion.standard,
      child: SizedBox(
        height: 44,
        child: Center(
          child: AnimatedSwitcher(duration: reduce ? JwMotion.instant : JwMotion.quick, child: content),
        ),
      ),
    );
  }
}

/// The "×3" streak pill.
///
/// Motion: it pops in from the strip's end at three quick matches, scale
/// first (360 ms, one small overshoot); each further match gives it a nudge;
/// it drifts up and fades after 4 s idle (300 ms). Reduce motion: it appears
/// and disappears in place.
class _ComboChip extends StatefulWidget {
  const _ComboChip({required this.combo});

  final int combo;

  @override
  State<_ComboChip> createState() => _ComboChipState();
}

class _ComboChipState extends State<_ComboChip> with TickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(vsync: this, duration: JwMotion.gentle);
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
  Timer? _idle;
  int _shown = 0;

  bool _initialised = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialised) {
      _initialised = true;
      if (widget.combo >= 3) _show();
    }
  }

  @override
  void didUpdateWidget(_ComboChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.combo != oldWidget.combo) {
      if (widget.combo >= 3) {
        _show();
      } else if (_shown > 0) {
        unawaited(_fade.reverse());
      }
    }
  }

  void _show() {
    _shown = widget.combo;
    _fade.value = 1;
    if (JwReduceMotion.of(context)) {
      _pop.value = 1;
    } else {
      _pop.forward(from: 0);
    }
    _idle?.cancel();
    _idle = Timer(const Duration(seconds: 4), () {
      if (mounted) unawaited(_fade.reverse());
    });
  }

  @override
  void dispose() {
    _idle?.cancel();
    _pop.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge([_pop, _fade]),
      builder: (context, _) {
        if (_fade.value == 0 || _shown < 3) return const SizedBox.shrink();
        // Grows a little per further match (MOTION_SPEC: 6 % steps), capped at
        // 1.12× so the scaled chip stays inside the counters row.
        final grow = 1 + (_shown - 3).clamp(0, 2) * 0.06;
        final pop = 0.4 + 0.6 * JwMotion.springPop.transform(_pop.value);
        return Padding(
          padding: const EdgeInsetsDirectional.only(start: 10),
          child: Opacity(
            opacity: _fade.value,
            child: Transform.translate(
              offset: Offset(0, -6 * (1 - _fade.value)),
              child: Transform.scale(
                scale: pop * grow * (0.9 + 0.1 * _fade.value),
                child: JwStrip(
                  children: [
                    JwReading(
                      icon: JwIcons.flame,
                      value: l.gameStreakValue(_shown),
                      semanticLabel: '${l.gameStreakValue(_shown)} ${l.gameStreakLabel}',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BoardArea extends ConsumerWidget {
  const _BoardArea({required this.provider, required this.controller, required this.faces});

  final NotifierProviderFamilyRef provider;
  final GameController controller;
  final List<TileFaceSpec>? faces;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (game, dealId, hint, coach, paused) = ref.watch(
      provider.select((s) => (s.game, s.dealId, s.hint ?? s.coach, s.hint == null ? s.coach : null, s.paused)),
    );
    final tileSize = ref.watch(settingsProvider.select((s) => s.value?.tileSize ?? TileSizePreference.medium));
    if (game == null || faces == null) return const SizedBox.expand();
    // The board is geometry, not text: tile positions, the left/right "free"
    // rule and hit-testing never mirror, whatever the reading direction.
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: BoardView(
          game: game,
          faces: faces!,
          events: controller.events,
          dealId: dealId,
          hint: hint,
          // Coach: point at one tile of the pair, then at its partner once
          // the first is selected.
          tapCue: switch (coach) {
            (final a, final b) => game.selected == a ? b : a,
            null => null,
          },
          faceDown: paused,
          faceSize: switch (tileSize) {
            TileSizePreference.small => TileFaceSize.small,
            TileSizePreference.medium => TileFaceSize.medium,
            TileSizePreference.large => TileFaceSize.large,
          },
          onTileTap: controller.tap,
        ),
      ),
    );
  }
}

class _Tools extends ConsumerWidget {
  const _Tools({required this.provider, required this.onHint, required this.onUndo, required this.onShuffle});

  final NotifierProviderFamilyRef provider;
  final VoidCallback onHint;
  final VoidCallback onUndo;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    void haptic() => ref.read(hapticsProvider).selection();
    final (freeHints, freeShuffles, canUndo, playing, hinting) = ref.watch(
      provider.select(
        (s) =>
            (s.freeHintsLeft, s.freeShufflesLeft, s.canUndo, s.phase == GamePhase.playing && !s.paused, s.hint != null),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Row(
            children: [
              Expanded(
                child: GameTool(
                  icon: JwIcons.hint,
                  label: l.gameToolHint,
                  count: freeHints > 0 ? freeHints : null,
                  accent: true,
                  // Stays pressed while the suggested pair glows.
                  held: hinting,
                  onPressed: playing ? onHint : null,
                  onHaptic: haptic,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GameTool(
                  icon: JwIcons.undo,
                  label: l.gameToolUndo,
                  onPressed: playing && canUndo ? onUndo : null,
                  onHaptic: haptic,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GameTool(
                  icon: JwIcons.shuffle,
                  label: l.gameToolShuffle,
                  count: freeShuffles > 0 ? freeShuffles : null,
                  onPressed: playing ? onShuffle : null,
                  onHaptic: haptic,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The board couldn't be opened.
class _Failed extends StatelessWidget {
  const _Failed({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        child: JwMoment(
          title: l.gameLoadFailed,
          body: l.gameLoadFailedBody,
          actionLabel: l.gameBackToCollection,
          onAction: onBack,
        ),
      ),
    );
  }
}
