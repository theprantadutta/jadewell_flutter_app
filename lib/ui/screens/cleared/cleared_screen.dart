import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/catalogue.dart';
import '../../../data/models/progress.dart';
import '../../../data/models/unlocks.dart';
import '../../../platform/ads/ad_service.dart';
import '../../../platform/analytics/analytics_service.dart';
import '../../../platform/audio/audio_service.dart';
import '../../../state/app_providers.dart' show sharedPreferencesProvider;
import '../../../state/data_providers.dart';
import '../../../state/entitlement_providers.dart';
import '../../../state/game/game_controller.dart' show kHeadStartHints;
import '../../../state/game/game_providers.dart';
import '../../../state/game/game_view_state.dart';
import '../../../state/platform_providers.dart';
import '../../../state/reminder_controller.dart' show ReminderPromptResult;
import '../../../state/store_listing_controller.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../theme/jw_tablet_scale.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/ad_tap_guard.dart';
import '../../widgets/fit_middle.dart';
import '../../widgets/reward_toast.dart';
import '../../widgets/widgets.dart';
import '../game/game_modals.dart';
import '../home/layout_labels.dart';
import 'cleared_next_up.dart';
import 'cleared_reminder_primer.dart';

/// Beat-sheet time (MOTION_SPEC §3, t0 = last pair gone) at which the game
/// screen hands over to this screen; the timeline continues from here.
const kClearedHandoffMs = 500;

/// Beat times (ms after t0).
abstract final class ClearedBeats {
  static const title = 500,
      koi = 560,
      medal = 800,
      time = 1250,
      best = 2500,
      stats = 2900,
      progress = 3400,
      actions = 3950;
  static const end = actions + 600;

  /// Taps after this skip to the final state.
  static const skipAfter = 1250;

  /// The actions take taps this long after the screen appears (ms), well
  /// before their beat; they fade in early then. An interstitial due on
  /// this screen holds every tap (AdTapGuard) until [kAdTapGuard] after it
  /// closes, so the actions are never under the ad's close button.
  static const actionsLiveAfter = 1500;
}

/// Board cleared: the title, what the clear was worth (a streak day, a new
/// best), the koi, 1–3 stars, the time, the numbers and what to do next; the
/// chapter and today's daily follow below. Then the optional "Head start"
/// offer.
///
/// Motion, all from one controller: the title leads; the koi swim in and
/// settle side by side (from 560 ms, 1.3 s); the stars land one by one on the
/// water with a small overshoot (120 ms apart); the time counts up, then the
/// numbers and the actions fade up. A tap skips to the end. Reduce motion:
/// everything fades in together (200 ms).
class ClearedScreen extends ConsumerStatefulWidget {
  const ClearedScreen({super.key, required this.layoutId});

  final String layoutId;

  @override
  ConsumerState<ClearedScreen> createState() => _ClearedScreenState();
}

class _ClearedScreenState extends ConsumerState<ClearedScreen> with TickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: ClearedBeats.end - kClearedHandoffMs),
  );
  late final Animation<double> _koi = CurvedAnimation(
    parent: _beat,
    curve: const Interval(
      (ClearedBeats.koi - kClearedHandoffMs) / (ClearedBeats.end - kClearedHandoffMs),
      (ClearedBeats.koi + 1300 - kClearedHandoffMs) / (ClearedBeats.end - kClearedHandoffMs),
    ),
  );
  AnimationController? _fadeIn;
  late final AnimationController _actionsIn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  ClearedResult? _result;
  bool _hapticDone = false;
  int _starsPopped = 0;
  bool _headStartChecked = false;
  String? _toast;

  /// The quiet "No more ads" link (see [_maybeShowNoAdsLink]).
  bool _noAdsLink = false;
  static const _noAdsLinkDayKey = 'cleared_no_ads_link_day';
  String _toastIcon = JwIcons.hint;

  double get _t => kClearedHandoffMs + _beat.value * (ClearedBeats.end - kClearedHandoffMs);

  @override
  void initState() {
    super.initState();
    final r = ref.read(lastClearedProvider);
    if (r == null || r.layoutId != widget.layoutId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go(AppRoutes.home);
      });
      return;
    }
    _result = r;
    ref.listenManual<bool>(clearInterstitialShownProvider, (_, shown) {
      if (shown) unawaited(_maybeShowNoAdsLink());
    }, fireImmediately: true);
    _beat.addListener(_onBeat);
    _beat.addStatusListener((s) {
      if (s == AnimationStatus.completed) _after(const Duration(milliseconds: 400), _maybeOfferHeadStart);
    });
  }

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || _result == null) return;
    _started = true;
    if (JwReduceMotion.of(context)) {
      _fadeIn = AnimationController(vsync: this, duration: const Duration(milliseconds: 200))..forward();
      _beat.value = 1;
      _hapticDone = true;
      _starsPopped = 3;
      ref.read(hapticsProvider).success();
      _after(const Duration(milliseconds: 600), _maybeOfferHeadStart);
    } else {
      unawaited(_beat.forward());
      _after(const Duration(milliseconds: ClearedBeats.actionsLiveAfter), () => unawaited(_actionsIn.forward()));
    }
  }

  final List<Timer> _timers = [];

  void _after(Duration d, VoidCallback f) {
    late Timer t;
    t = Timer(d, () {
      _timers.remove(t);
      if (mounted) f();
    });
    _timers.add(t);
  }

  void _onBeat() {
    final t = _t;
    if (!_hapticDone && t >= ClearedBeats.medal) {
      _hapticDone = true;
      ref.read(hapticsProvider).success();
    }
    final stars = _result?.stars ?? 0;
    while (_starsPopped < stars && t >= _starStart(_starsPopped) + 120) {
      _starsPopped++;
      ref.read(audioProvider).play(Sfx.star);
    }
  }

  static double _starStart(int i) => ClearedBeats.medal + 250 + i * 120.0;

  void _skip() {
    if (_beat.isAnimating && _t >= ClearedBeats.skipAfter) _beat.value = 1;
  }

  /// "No more ads": a quiet text link to the purchase screen, only on a
  /// visit where an interstitial was shown, at most once per local day,
  /// never in the player's first 5 boards, and only while something that
  /// removes ads is on sale and not owned. No sheet, no nagging.
  Future<void> _maybeShowNoAdsLink() async {
    if (_noAdsLink || !mounted) return;
    if (ref.read(entitlementProvider).adsRemoved) return;
    if (ref.read(purchaseServiceProvider).current.products.isEmpty) return;
    final prefs = ref.read(sharedPreferencesProvider);
    final now = DateTime.now();
    final today = '${now.year}-${now.month}-${now.day}';
    if (prefs.getString(_noAdsLinkDayKey) == today) return;
    final cleared = (await ref.read(statsRepositoryProvider).watch().first).boardsCleared;
    if (cleared <= 5 || !mounted) return;
    await prefs.setString(_noAdsLinkDayKey, today);
    if (mounted) setState(() => _noAdsLink = true);
  }

  Future<void> _maybeOfferHeadStart() async {
    if (_headStartChecked || !mounted) return;
    _headStartChecked = true;
    final ads = ref.read(adServiceProvider);
    // A good clear may ask for a review (rare: ReviewPolicy). Never right
    // after an interstitial, and the head-start offer waits for another board.
    if (!ref.read(clearInterstitialShownProvider) &&
        await ref.read(reviewPrompterProvider).maybeAskAfterClear(stars: _result?.stars ?? 0)) {
      return;
    }
    if (!mounted) return;
    // The daily-reminder primer, for players who never reach Home on day
    // 0. Never in a visit with an interstitial (or the review, above).
    final starter = ref.read(catalogueProvider).value?.isStarter(widget.layoutId) ?? true;
    if (!ref.read(clearInterstitialShownProvider)) {
      final answer = await maybeAskReminderOnCleared(context, ref, starter: starter);
      if (answer != null) {
        if (answer == ReminderPromptResult.accepted && mounted) {
          _showToast(AppLocalizations.of(context).reminderPromptOn, icon: JwIcons.bell);
        }
        return;
      }
    }
    if (!mounted) return;
    // Never stack a rewarded interstitial on top of an interstitial, and
    // never offer a video right after the starter board (a new player's
    // first clear).
    // Remove ads alone hides it (a video offer that appears on its own);
    // Plus owners get it as a free perk, same rules otherwise.
    final plus = ads.plus;
    if ((ads.adsRemoved && !plus) || ref.read(headStartBonusProvider) > 0 || ref.read(clearInterstitialShownProvider)) {
      return;
    }
    if (ref.read(catalogueProvider).value?.isStarter(widget.layoutId) ?? true) return;
    final analytics = ref.read(analyticsProvider);
    void log(String result) => unawaited(
      analytics.log(AnalyticsEvents.rewardOffer, {
        'layout_id': widget.layoutId,
        'kind': 'head_start',
        'result': result,
      }),
    );
    log('shown');
    final bonus = ref.read(headStartBonusProvider.notifier);
    Future<RewardResult> watch() async {
      final result = await ads.showRewardedInterstitial(RewardedInterstitialPlacement.headStart);
      if (result.granted) bonus.grant(kHeadStartHints);
      return result;
    }

    final result = await showJwModal<RewardResult>(
      context,
      builder: (ctx) {
        final l = AppLocalizations.of(ctx);
        return plus
            ? RewardOfferSheet(
                title: l.clearedHeadStartTitle,
                body: l.clearedHeadStartPlusBody,
                icon: JwIcons.hint,
                plusLabel: l.rewardPlusTake,
                watch: watch,
              )
            : RewardedIntroSheet(
                title: l.clearedHeadStartTitle,
                body: l.clearedHeadStartBody,
                icon: JwIcons.hint,
                watch: watch,
              );
      },
    );
    log(switch (result) {
      null => 'declined',
      RewardResult.earned => plus ? 'plus' : 'accepted',
      _ => 'unavailable',
    });
    if (result == null || !mounted) return;
    result.granted
        ? _showToast(AppLocalizations.of(context).clearedHeadStartGranted)
        : showRewardToast(context, result);
  }

  void _showToast(String message, {String icon = JwIcons.hint}) {
    setState(() {
      _toast = message;
      _toastIcon = icon;
    });
    _after(const Duration(milliseconds: 2600), () => setState(() => _toast = null));
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _beat.dispose();
    _actionsIn.dispose();
    _fadeIn?.dispose();
    super.dispose();
  }

  double _p(num start, num duration) => ((_t - start) / duration).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final r = _result;
    if (r == null) {
      return ColoredBox(
        color: jw.surface,
        child: const PondBackground(decor: PondDecor.water),
      );
    }
    final catalogue = ref.watch(catalogueProvider).value;
    final progress = ref.watch(progressProvider).value;
    final nextUp = NextUpData.from(catalogue, progress, ref.watch(dailyProvider).value);

    Widget content = AnimatedBuilder(
      animation: Listenable.merge([_beat, _actionsIn]),
      builder: (context, _) => _content(context, r, catalogue, progress, nextUp),
    );
    if (_fadeIn != null) content = FadeTransition(opacity: _fadeIn!, child: content);

    // The board was replaced by this screen: Back goes home, not out of the app.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(AppRoutes.home);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: jw.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: Material(
          type: MaterialType.transparency,
          child: ColoredBox(
            color: jw.surface,
            child: PondBackground(
              decor: PondDecor.water,
              child: DefaultTextStyle(
                style: jw.text.body,
                child: SafeArea(
                  // Holds every tap while an interstitial is due or on screen
                  // and just after it closes (the skip tap included).
                  child: AdTapGuard(
                    child: Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: (_) => _skip(),
                      child: Stack(
                        children: [
                          Positioned.fill(child: content),
                          // Top, so it never covers the actions.
                          Positioned(
                            left: 16,
                            right: 16,
                            top: 8,
                            child: Center(
                              child: AnimatedSwitcher(
                                duration: JwMotion.quick,
                                child: _toast == null
                                    ? const SizedBox.shrink()
                                    : JwToast(key: ValueKey(_toast), message: _toast!, icon: _toastIcon),
                              ),
                            ),
                          ),
                        ],
                      ),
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

  Widget _content(
    BuildContext context,
    ClearedResult r,
    Catalogue? catalogue,
    Map<String, LayoutProgress>? progress,
    NextUpData nextUp,
  ) {
    final l = AppLocalizations.of(context);
    final chapterName = r.isDaily ? l.gameDailyChapter : LayoutLabels.name(l, r.chapterId, r.chapterName);

    // Chapter progress (live from the repository).
    int? chapterCleared, chapterTotal;
    LayoutInfo? next;
    var nextOpen = false;
    if (catalogue != null && progress != null && !r.isDaily) {
      final ch = catalogue.chapters.where((c) => c.id == r.chapterId).firstOrNull;
      if (ch != null) {
        chapterCleared = Unlocks.chapterClears(catalogue, ch.id, progress);
        chapterTotal = ch.layoutIds.length;
      }
      // "Next" = the next open layout in collection order that isn't cleared
      // yet (skipping locked ones), else any open one; never this board.
      // After the starter board: the first such layout of the collection.
      final starter = catalogue.isStarter(r.layoutId);
      final all = catalogue.chapterLayouts.toList();
      final at = starter ? -1 : all.indexWhere((l) => l.id == r.layoutId);
      LayoutInfo? pick({required bool uncleared}) {
        for (var k = 1; k <= all.length; k++) {
          final cand = all[(at + k) % all.length];
          if (cand.id == r.layoutId) continue;
          if (Unlocks.layout(catalogue, cand.id, progress).locked) continue;
          if (uncleared && (progress[cand.id]?.cleared ?? false)) continue;
          return cand;
        }
        return null;
      }

      // A warm-up board leads to the next warm-up board first.
      next =
          catalogue.starterAfter(r.layoutId) ??
          (at < 0 && !starter ? null : (pick(uncleared: true) ?? pick(uncleared: false)));
      nextOpen = next != null;
    }

    final daily = nextUp.daily;
    final below = <Widget>[
      if (chapterCleared != null && chapterTotal != null)
        _chapterRow(l, catalogue!, r, chapterName, chapterCleared, chapterTotal, nextUp.unlock)
      else if (catalogue != null && nextUp.unlock != null)
        JwListRow(icon: JwIcons.lock, title: nextUnlockLabel(l, catalogue, nextUp.unlock!)),
      if (daily != null && !r.isDaily)
        ClearedDailyRow(
          done: daily.clearedToday,
          streak: daily.streak,
          onHaptic: ref.read(hapticsProvider).selection,
          onTap: () => context.go(AppRoutes.daily),
        ),
    ];
    return JwContentWidth(
      maxWidth: 640,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _topBar(context, r, chapterName),
          Expanded(
            // The next steps stay in reach whatever the screen or text size;
            // everything above them scrolls.
            child: JwScrollFade(
              top: 18,
              bottom: 24,
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  // The koi give way first, so everything shows at once;
                  // it scrolls only when even small koi don't fit.
                  child: FitMiddle(
                    height: box.maxHeight,
                    top: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(height: box.maxHeight > 560 ? 22 : 8),
                        _title(context, r, daily),
                      ],
                    ),
                    middle: _pond(context, r),
                    bottom: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _time(context, r),
                        const SizedBox(height: 18),
                        Padding(padding: const EdgeInsets.symmetric(horizontal: 22), child: _stats(context, r)),
                        if (below.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
                            child: _fadeUp(_p(ClearedBeats.progress, 600), JwListGroup(children: below)),
                          ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
            // Their beat, or earlier once they take taps (actionsLiveAfter).
            child: _fadeUp(
              math.max(_p(ClearedBeats.actions, 600), _actionsIn.value),
              Column(
                children: [
                  _actions(context, r, next, nextOpen),
                  if (_noAdsLink)
                    GetPlusLink(
                      key: const ValueKey('cleared-no-more-ads'),
                      label: l.clearedNoMoreAds,
                      onPressed: () => context.push(AppRoutes.storeFrom('cleared')),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fadeUp(double p, Widget child, {double distance = 14}) {
    final c = JwMotion.easeOutSoft.transform(p);
    return IgnorePointer(
      ignoring: p < 0.5,
      child: Opacity(
        opacity: c.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, distance * (1 - c)), child: child),
      ),
    );
  }

  Widget _topBar(BuildContext context, ClearedResult r, String chapterName) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(19.5, 8, 19.5, 0),
      child: Row(
        children: [
          JwIconButton(icon: JwIcons.back, semanticLabel: l.navBack, onPressed: () => context.go(AppRoutes.home)),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: JwTag(
                  '${r.isDaily ? l.dailyTitle : chapterName} · ${LayoutLabels.name(l, r.layoutId, r.layoutName)}',
                ),
              ),
            ),
          ),
          if (r.isDaily)
            JwIconButton(
              icon: JwIcons.trophy,
              semanticLabel: l.clearedLeaderboard,
              onPressed: () => context.go(AppRoutes.leaderboard),
            )
          else
            JwIconButton(
              icon: JwIcons.grid,
              semanticLabel: l.clearedCollection,
              onPressed: () => context.go(AppRoutes.collection),
            ),
        ],
      ),
    );
  }

  Widget _title(BuildContext context, ClearedResult r, DailyStatus? daily) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final (icon, line) = _worth(l, r, daily);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Column(
        children: [
          _fadeUp(
            _p(ClearedBeats.title, 500),
            Semantics(
              header: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(l.clearedBoardTitle, maxLines: 1, style: jw.text.display),
              ),
            ),
          ),
          if (line != null) ...[
            const SizedBox(height: 9),
            _fadeUp(
              _p(ClearedBeats.title + 160, 500),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  JwIcon(icon, size: 20, color: jw.textPrimary),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(line, textAlign: TextAlign.center, style: jw.text.body),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// What this clear was worth: the daily streak, else how it compares with
  /// the player's best.
  static (String, String?) _worth(AppLocalizations l, ClearedResult r, DailyStatus? daily) {
    final improvement = r.improvementMs;
    if (r.isDaily && (daily?.streak ?? 0) > 0) return (JwIcons.flame, l.homeDailyStreak(daily!.streak));
    if (improvement != null && improvement >= 1000) {
      return (JwIcons.star, '${l.clearedNewBest} · ${l.clearedFaster(formatClock(improvement))}');
    }
    // Beat the old best by under a second: "0:00 faster" reads as a tie.
    if (improvement != null) return (JwIcons.star, l.clearedNewBest);
    if (r.firstClear || r.isNewBest) return (JwIcons.star, l.clearedFirstClear);
    if (r.previousBestMs != null) return (JwIcons.clock, l.clearedBest(formatClock(r.previousBestMs!)));
    return (JwIcons.star, null);
  }

  /// The koi, with the stars at the water's edge.
  Widget _pond(BuildContext context, ClearedResult r) {
    final l = AppLocalizations.of(context);
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        // Smaller on a tablet, so the chapter's progress shows above the buttons.
        constraints: BoxConstraints(maxWidth: JwTabletScale.isTablet(context) ? 370 : 520),
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: KoiScene(arrive: _koi),
            ),
            Semantics(
              label: l.clearedStarsSemantics(r.stars),
              excludeSemantics: true,
              child: SizedBox(
                height: 48,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 14),
                      _star(i < r.stars, _p(_starStart(i), 460), i == 1 ? 45 : 35),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _star(bool earned, double p, double size) {
    final jw = context.jw;
    final c = JwMotion.springPop.transform(p);
    return Opacity(
      opacity: p == 0 ? 0 : (p * 4).clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, -22 * (1 - c)),
        child: Transform.scale(
          scale: 0.4 + 0.6 * c,
          child: Padding(
            padding: EdgeInsets.only(bottom: size > 40 ? 3 : 0),
            child: CustomPaint(
              size: Size.square(size),
              painter: JwStarPainter(earned ? jw.star : StarRow.emptyColor(jw)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _time(BuildContext context, ClearedResult r) {
    final l = AppLocalizations.of(context);
    final count = Curves.easeOutCubic.transform(_p(ClearedBeats.time, 1100));
    return Semantics(
      label: l.clearedTimeSemantics(formatClock(r.timeMs)),
      excludeSemantics: true,
      child: _fadeUp(
        _p(ClearedBeats.time, 400),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(formatClock((r.timeMs * count).round()), style: context.jw.text.numXl),
        ),
      ),
    );
  }

  Widget _stats(BuildContext context, ClearedResult r) {
    final l = AppLocalizations.of(context);
    final count = JwMotion.easeOutSoft.transform(_p(ClearedBeats.stats, 600));
    String n(int v) => '${(v * count).round()}';
    return _fadeUp(
      _p(ClearedBeats.stats, 600),
      JwMetrics(
        items: [
          (value: n(r.stats.tilesMatched), label: l.clearedTilesMatched, child: null),
          (value: n(r.stats.longestStreak), label: l.clearedLongestStreak, child: null),
          (value: n(r.stats.hintsUsed), label: l.clearedHintsUsed(r.stats.hintsUsed), child: null),
        ],
      ),
    );
  }

  Widget _chapterRow(
    AppLocalizations l,
    Catalogue catalogue,
    ClearedResult r,
    String name,
    int cleared,
    int total,
    NextUnlock? unlock,
  ) {
    final popped = _t >= ClearedBeats.progress;
    final filled = popped || !r.firstClear ? cleared : math.max(0, cleared - 1);
    return JwListRow(
      icon: JwIcons.grid,
      title: name,
      subtitle: unlock == null ? null : nextUnlockLabel(l, catalogue, unlock),
      value: l.clearedChapterCount(filled, total),
      below: JwSegmentedProgress(segments: total, filled: filled, semanticLabel: name),
    );
  }

  Widget _actions(BuildContext context, ClearedResult r, LayoutInfo? next, bool nextOpen) {
    final l = AppLocalizations.of(context);
    void haptic() => ref.read(hapticsProvider).light();
    Widget main(String label, String icon, VoidCallback onPressed, {String? semantics}) => JwButton.primary(
      label: label,
      icon: icon,
      expand: true,
      semanticLabel: semantics,
      onHaptic: haptic,
      onPressed: onPressed,
    );
    Widget side(String label, String icon, VoidCallback onPressed) =>
        JwButton.secondary(label: label, icon: icon, expand: true, onPressed: onPressed);

    void collection() => context.go(AppRoutes.collection);
    final Widget primary;
    final List<Widget> secondary;
    if (r.isDaily) {
      primary = main(l.clearedLeaderboard, JwIcons.trophy, () => context.go(AppRoutes.leaderboard));
      secondary = [
        side(l.clearedReplay, JwIcons.replay, () => context.go(AppRoutes.dailyPlay)),
        side(l.clearedLayouts, JwIcons.grid, collection),
      ];
    } else {
      final replay = side(l.clearedReplay, JwIcons.replay, () => context.go(AppRoutes.game(r.layoutId)));
      if (next != null && nextOpen) {
        final label = l.clearedNext(LayoutLabels.layoutName(l, next));
        primary = main(
          label,
          JwIcons.arrow,
          () => context.go(AppRoutes.game(next.id)),
          semantics: '$label ${l.clearedNextTiles(next.tileCount)}',
        );
        secondary = [replay, side(l.clearedLayouts, JwIcons.grid, collection)];
      } else {
        primary = main(l.clearedCollection, JwIcons.grid, collection);
        secondary = [replay];
      }
    }
    return Column(
      children: [
        primary,
        const SizedBox(height: 13),
        Row(
          children: [
            for (var i = 0; i < secondary.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: secondary[i]),
            ],
          ],
        ),
      ],
    );
  }
}
