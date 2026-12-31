import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/catalogue.dart';
import '../../../data/models/progress.dart';
import '../../../data/models/unlocks.dart';
import '../../../state/data_providers.dart';
import '../../../state/platform_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/locale_text.dart';
import '../../router.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/skeleton/jw_skeleton.dart';
import '../../widgets/widgets.dart';
import '../daily/streak_week.dart';
import '../home/layout_labels.dart' hide formatClock;
import '../settings/screen_chrome.dart';

/// Statistics: all-time totals, the streak, the last 7 days, the collection,
/// how the player plays and best times.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key, this.clock = DateTime.now});

  /// For tests: "today" for the 7-day chart labels.
  final DateTime Function() clock;

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  /// The numbers were read ahead (Home does): the cards come in with the page.
  /// Only numbers that arrive later fade up on their own.
  late final bool _late = ref.read(statsProvider).value == null;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final stats = ref.watch(statsProvider).value;
    final catalogue = ref.watch(catalogueProvider).value;
    final progress = ref.watch(progressProvider).value;
    final daily = ref.watch(dailyProvider).value;
    final haptics = ref.read(hapticsProvider);
    final bottom = 32 + MediaQuery.paddingOf(context).bottom;

    Widget body = const SizedBox.shrink();
    if (stats == null) {
      // The skeleton shows (below).
    } else if (stats.isEmpty) {
      final first = catalogue?.chapterLayouts.firstOrNull;
      body = JwMomentPage(
        child: JwFadeUp(
          enabled: _late,
          child: JwMoment(
            title: l.statsEmptyTitle,
            body: l.statsEmptyBody,
            actionLabel: l.statsEmptyAction,
            onHaptic: haptics.light,
            onAction: first == null ? null : () => context.push(AppRoutes.game(first.id)),
          ),
        ),
      );
    } else {
      final fmt = NumberFormat.decimalPattern(l.localeName);
      String n(int v) => latinDigits(fmt.format(v));
      body = ListView(
        padding: EdgeInsets.fromLTRB(22, 0, 22, bottom),
        children: [
          JwSectionTitle(l.statsAllTime, top: 16),
          JwFadeUp(
            enabled: _late,
            child: JwMetrics(
              twoLines: true,
              items: [
                (value: n(stats.gamesPlayed), label: l.statsGamesPlayed, child: null),
                (value: n(stats.boardsCleared), label: l.statsBoardsCleared, child: null),
                (value: n(stats.tilesMatched), label: l.statsTilesMatched, child: null),
              ],
            ),
          ),
          const SizedBox(height: 10),
          JwFadeUp(
            enabled: _late,
            child: JwMetrics(
              twoLines: true,
              items: [
                (value: formatClock(stats.timePlayedMs), label: l.statsTimePlayed, child: null),
                (value: '${n(stats.winRate)}%', label: l.statsWinRate, child: null),
                (value: n(stats.starsEarned), label: l.statsStarsEarned, child: null),
              ],
            ),
          ),
          if (daily != null) ...[
            const SizedBox(height: 14),
            JwFadeUp(
              enabled: _late,
              index: 1,
              child: StreakWeek(
                daily: daily,
                note: stats.bestStreak > 0 ? sentenceCaseFor(context, l.statsDayStreakBest(stats.bestStreak)) : null,
              ),
            ),
          ],
          JwSectionTitle(
            l.statsLast7Days,
            trailing: Text(
              l.statsGamesCount(stats.last7Days.fold(0, (a, b) => a + b)),
              style: context.jw.text.callout.copyWith(color: context.jw.textMuted),
            ),
          ),
          JwFadeUp(
            enabled: _late,
            index: 2,
            child: _WeekChart(days: stats.last7Days, today: widget.clock()),
          ),
          if (catalogue != null && progress != null) ..._collection(context, catalogue, progress),
          ..._records(context, stats, n),
          if (catalogue != null && progress != null) ..._bestTimes(context, catalogue, progress),
        ],
      );
    }

    return JwPage(
      title: l.statsTitle,
      onHaptic: haptics.selection,
      child: JwSkeletonSwitcher(
        loading: stats == null,
        skeleton: const JwSkeletonPage(heights: [87, 142, 146, 165]),
        builder: (_) => body,
      ),
    );
  }

  List<Widget> _collection(BuildContext context, Catalogue catalogue, Map<String, LayoutProgress> progress) {
    final l = AppLocalizations.of(context);
    return [
      JwSectionTitle(l.clearedCollection),
      JwFadeUp(
        enabled: _late,
        index: 3,
        child: JwListGroup(
          children: [
            for (final c in catalogue.chapters)
              () {
                final a = Unlocks.chapter(catalogue, c.id, progress);
                final name = LayoutLabels.chapterName(l, c);
                return JwListRow(
                  key: ValueKey('stats-chapter-${c.id}'),
                  title: name,
                  value: '${a.cleared} / ${a.total}',
                  semanticLabel: '$name, ${l.homeLayoutsCleared(a.cleared, a.total)}',
                  below: ExcludeSemantics(child: JwProgressTrack(value: a.cleared / a.total)),
                );
              }(),
          ],
        ),
      ),
    ];
  }

  List<Widget> _records(BuildContext context, PlayerStats stats, String Function(int) n) {
    final l = AppLocalizations.of(context);
    final average = stats.averageClearMs;
    return [
      JwSectionTitle(l.statsDetails),
      JwFadeUp(
        enabled: _late,
        index: 4,
        child: JwListGroup(
          children: [
            if (average != null)
              JwListRow(icon: JwIcons.clock, title: l.statsAverageClear, value: formatClock(average)),
            JwListRow(icon: JwIcons.pairs, title: l.statsMatchesInARow, value: n(stats.longestMatchStreak)),
            JwListRow(icon: JwIcons.sparkle, title: l.statsNoHelp, value: n(stats.noHelpClears)),
            JwListRow(icon: JwIcons.cal, title: l.statsDailiesCleared, value: n(stats.dailiesCleared)),
            JwListRow(icon: JwIcons.hint, title: l.statsHintsUsed, value: n(stats.hintsUsed)),
            JwListRow(icon: JwIcons.undo, title: l.statsUndosUsed, value: n(stats.undos)),
            JwListRow(icon: JwIcons.shuffle, title: l.statsShufflesUsed, value: n(stats.shufflesUsed)),
          ],
        ),
      ),
    ];
  }

  List<Widget> _bestTimes(BuildContext context, Catalogue catalogue, Map<String, LayoutProgress> progress) {
    final l = AppLocalizations.of(context);
    final rows = [
      for (final p in progress.values)
        if (p.bestTimeMs != null && catalogue.layouts[p.layoutId] != null && !catalogue.layouts[p.layoutId]!.isDaily)
          (info: catalogue.layouts[p.layoutId]!, ms: p.bestTimeMs!),
    ]..sort((a, b) => a.ms.compareTo(b.ms));
    if (rows.isEmpty) return const [];
    return [
      JwSectionTitle(l.statsBestTimes),
      JwFadeUp(
        enabled: _late,
        index: 5,
        child: JwListGroup(
          children: [
            for (final r in rows)
              JwListRow(
                leading: JwDisc(
                  child: SizedBox.square(dimension: 24, child: JwSilhouette(tiles: LayoutLabels.tiles(r.info))),
                ),
                title: LayoutLabels.layoutName(l, r.info),
                value: formatClock(r.ms),
                semanticLabel: '${LayoutLabels.layoutName(l, r.info)}, ${formatClock(r.ms)}',
              ),
          ],
        ),
      ),
    ];
  }
}

/// Games per day, oldest first, today in full jade.
///
/// Motion: the oldest day leads and each next bar follows 40 ms later, so the
/// growth runs towards today and ends there (360 ms a bar, slowing into
/// place). Reduce motion: they are simply there.
class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.days, required this.today});

  /// Oldest first; last = today.
  final List<int> days;
  final DateTime today;

  /// Bar [i]'s own progress at [t] of the 600 ms run.
  static double _grown(double t, int i) => JwMotion.easeOutSoft.transform(((t * 600 - 40 * i) / 360).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final narrow = DateFormat('EEEEE', l.localeName);
    final full = DateFormat('EEEE', l.localeName);
    final values = days.length >= 7 ? days.sublist(days.length - 7) : [...List.filled(7 - days.length, 0), ...days];
    final peak = math.max(1, values.reduce(math.max));
    DateTime day(int i) => today.subtract(Duration(days: 6 - i));
    return JwPanel(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: JwReduceMotion.of(context) ? Duration.zero : JwMotion.slow,
        builder: (context, t, _) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < 7; i++)
              Semantics(
                label: '${full.format(day(i))}, ${l.statsGamesCount(values[i])}',
                excludeSemantics: true,
                child: Column(
                  children: [
                    SizedBox(
                      height: 80,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: values[i] == 0 ? jw.disc : jw.accent.withValues(alpha: i == 6 ? 1 : 0.55),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: SizedBox(width: 26, height: 14 + 66 * _grown(t, i) * values[i] / peak),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(narrow.format(day(i)), style: jw.text.callout.copyWith(color: jw.textMuted)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
