import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/catalogue.dart';
import '../../../data/models/progress.dart';
import '../../../state/data_providers.dart';
import '../../../state/platform_providers.dart';
import '../../components/components.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/locale_text.dart';
import '../../router.dart';
import '../../theme/clay.dart';
import '../../theme/jw_background.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/empty_state/jw_empty_state.dart';
import '../../widgets/skeleton/jw_skeleton.dart';
import '../../widgets/widgets.dart';
import '../home/layout_labels.dart';
import '../settings/screen_chrome.dart' show kMetaBlobs;

/// Statistics (screens 14, 17c).
class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key, this.clock = DateTime.now});

  /// For tests: "today" for the 7-day chart labels.
  final DateTime Function() clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final stats = ref.watch(statsProvider).value;
    final catalogue = ref.watch(catalogueProvider).value;
    final progress = ref.watch(progressProvider).value;
    final haptics = ref.read(hapticsProvider);

    Widget body;
    if (stats == null) {
      body = const JwSkeletonScope(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 22, 16, 0),
          child: Column(
            children: [
              Row(children: [Expanded(child: JwSkeletonBox(height: 108, radius: 26)), SizedBox(width: 14), Expanded(child: JwSkeletonBox(height: 108, radius: 26))]),
              SizedBox(height: 14),
              Row(children: [Expanded(child: JwSkeletonBox(height: 108, radius: 26)), SizedBox(width: 14), Expanded(child: JwSkeletonBox(height: 108, radius: 26))]),
              SizedBox(height: 14),
              JwSkeletonBox(height: 186, radius: 26),
            ],
          ),
        ),
      );
    } else if (stats.isEmpty) {
      final first = catalogue?.chapterLayouts.firstOrNull;
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 32),
        children: [
          _StatGrid(stats: stats, empty: true),
          const SizedBox(height: 48),
          JwFadeUp(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: JwEmptyState(
                illustration: const JwEmptyBars(),
                title: l.statsEmptyTitle,
                body: l.statsEmptyBody,
                actionLabel: l.statsEmptyAction,
                actionIcon: JwIcons.play,
                onHaptic: haptics.light,
                onAction: first == null ? null : () => context.push(AppRoutes.game(first.id)),
              ),
            ),
          ),
        ],
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 32),
        children: [
          JwFadeUp(child: _StatGrid(stats: stats)),
          const SizedBox(height: 14),
          JwFadeUp(index: 1, child: _WeekChart(days: stats.last7Days, today: clock())),
          if (catalogue != null && progress != null) ..._bestTimes(context, catalogue, progress),
        ],
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: jw.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: JwBackground(
          blobs: kMetaBlobs,
          child: SafeArea(
            bottom: false,
            child: JwContentWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Row(
                      children: [
                        JwIconButton(
                          icon: JwIcons.back,
                          semanticLabel: l.navBack,
                          onHaptic: haptics.selection,
                          onPressed: () => context.canPop() ? context.pop() : context.go(AppRoutes.home),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(header: true, child: Text(l.statsTitle, style: jw.text.h1.copyWith(fontSize: 26, height: 1.15))),
                              Text(l.statsAllTime, style: jw.text.body.copyWith(fontSize: 15.5, color: jw.textMuted, height: 1.3)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(child: JwScrollFade(top: 22, child: body)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _bestTimes(BuildContext context, Catalogue catalogue, Map<String, LayoutProgress> progress) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final rows = [
      for (final p in progress.values)
        if (p.bestTimeMs != null && catalogue.layouts[p.layoutId] != null && !catalogue.layouts[p.layoutId]!.isDaily)
          (info: catalogue.layouts[p.layoutId]!, ms: p.bestTimeMs!),
    ]..sort((a, b) => a.ms.compareTo(b.ms));
    if (rows.isEmpty) return const [];
    final layouts = catalogue.chapterLayouts.toList();
    final plateIndex = {for (var i = 0; i < layouts.length; i++) layouts[i].id: i};
    return [
      const SizedBox(height: 30),
      JwFadeUp(
        index: 2,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: [
              Transform.translate(
                offset: const Offset(0, -1.5),
                child: const IconBadge(icon: JwIcons.clock, fill: JwFill.yellow, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(child: Semantics(header: true, child: Text(l.statsBestTimes, style: jw.text.h3.copyWith(fontSize: 21)))),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      JwFadeUp(
        index: 3,
        child: JwListGroup(
          children: [
            for (final r in rows)
              Semantics(
                label: '${LayoutLabels.layoutName(l, r.info)}, ${formatClock(r.ms)}',
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      // The layout's coloured plate, as on its collection card.
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: FillBox(
                          fill: JwFills.plate(plateIndex[r.info.id] ?? 0),
                          radius: 13,
                          edge: 3,
                          glow: false,
                          width: 40,
                          height: 40,
                          padding: const EdgeInsets.all(5),
                          child: JwSilhouette(tiles: LayoutLabels.tiles(r.info)),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(child: Text(LayoutLabels.layoutName(l, r.info), style: jw.text.button.copyWith(fontSize: 16.5))),
                      Text(formatClock(r.ms), style: jw.text.numM.copyWith(fontSize: 17, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ];
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.stats, this.empty = false});

  final PlayerStats stats;
  final bool empty;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final fmt = NumberFormat.decimalPattern(l.localeName);
    String format(int v) => latinDigits(fmt.format(v));
    final cards = [
      _StatCard(icon: JwIcons.grid, fill: JwFill.purple, value: format(stats.gamesPlayed), label: l.statsGamesPlayed, empty: empty),
      _StatCard(icon: JwIcons.check, fill: JwFill.mint, value: format(stats.boardsCleared), label: l.statsBoardsCleared, empty: empty),
      _StatCard(icon: JwIcons.tile, fill: JwFill.sky, value: format(stats.tilesMatched), label: l.statsTilesMatched, empty: empty),
      _StatCard(
        icon: JwIcons.flame,
        fill: JwFill.coral,
        value: format(stats.currentStreak),
        label: stats.bestStreak > 0 ? l.statsDayStreakBest(stats.bestStreak) : l.statsDayStreak,
        empty: empty,
      ),
    ];
    return Column(
      children: [
        Row(children: [Expanded(child: cards[0]), const SizedBox(width: 14), Expanded(child: cards[1])]),
        const SizedBox(height: 14),
        Row(children: [Expanded(child: cards[2]), const SizedBox(width: 14), Expanded(child: cards[3])]),
      ],
    );
  }
}

/// Stat card (§11): raised, radius 24, a 34 pt coloured badge, the value
/// in mono and a caption. Empty (17c): sunken, badge at 55 %, value muted.
class _StatCard extends StatelessWidget {
  const _StatCard({required this.icon, required this.fill, required this.value, required this.label, this.empty = false});

  final String icon;
  final JwFill fill;
  final String value;
  final String label;
  final bool empty;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final badge = IconBadge(icon: icon, fill: fill, size: 34);
    return Semantics(
      label: '$value $label',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: jw.clay(empty ? ClayLevel.sunken : ClayLevel.raised, radius: 24),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: empty ? Opacity(opacity: 0.55, child: badge) : badge,
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  value,
                  style: jw.text.numL.copyWith(fontSize: 31, height: 1.15, color: empty ? jw.textMuted : jw.textPrimary),
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: jw.text.callout.copyWith(fontSize: 15, fontWeight: FontWeight.w500, color: jw.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Week chart bar fills, Monday-first look of screen 14 (sky, pink, mint,
/// yellow, coral, purple, purple) applied oldest → today.
const List<JwFill> weekBarFills = [JwFill.sky, JwFill.pink, JwFill.mint, JwFill.yellow, JwFill.coral, JwFill.purple, JwFill.purple];

class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.days, required this.today});

  /// Oldest first; last = today.
  final List<int> days;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final narrow = DateFormat('EEEEE', l.localeName);
    final full = DateFormat('EEEE', l.localeName);
    final values = days.length >= 7 ? days.sublist(days.length - 7) : [...List.filled(7 - days.length, 0), ...days];
    final total = values.fold(0, (a, b) => a + b);
    final peak = math.max(1, values.reduce(math.max));
    return DecoratedBox(
      decoration: jw.clay(ClayLevel.raised, radius: 26),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Semantics(header: true, child: Text(l.statsLast7Days, style: jw.text.h3.copyWith(fontSize: 18.5)))),
                Text(l.statsGamesCount(total), style: jw.text.callout.copyWith(fontWeight: FontWeight.w400, color: jw.textMuted)),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 112,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 7; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(
                      child: Semantics(
                        label: '${full.format(today.subtract(Duration(days: 6 - i)))}, ${l.statsGamesCount(values[i])}',
                        excludeSemantics: true,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: values[i] / peak),
                          duration: JwReduceMotion.of(context) ? Duration.zero : const Duration(milliseconds: 1000),
                          curve: JwMotion.easeOutSoft,
                          // Fill bars (edge 3); a day without games is a sunken stub.
                          builder: (context, t, _) => values[i] == 0
                              ? DecoratedBox(
                                  decoration: jw.clay(ClayLevel.sunken, radius: 12),
                                  child: const SizedBox(height: 18, width: double.infinity),
                                )
                              : Padding(
                                  padding: const EdgeInsets.only(bottom: 3),
                                  child: DecoratedBox(
                                    decoration: jw.fill(weekBarFills[i], radius: 14, edge: 3, glow: false),
                                    child: SizedBox(height: 23 + 86 * t, width: double.infinity),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (var i = 0; i < 7; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      narrow.format(today.subtract(Duration(days: 6 - i))),
                      textAlign: TextAlign.center,
                      style: jw.text.callout.copyWith(fontWeight: FontWeight.w400, color: jw.textMuted),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
