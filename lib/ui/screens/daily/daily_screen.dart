import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/catalogue.dart';
import '../../../data/models/progress.dart';
import '../../../data/repositories/social_repository.dart';
import '../../../state/data_providers.dart';
import '../../../state/platform_providers.dart';
import '../../../state/social_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/locale_text.dart';
import '../../router.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/skeleton/jw_skeleton.dart';
import '../../widgets/widgets.dart';
import '../home/layout_labels.dart' hide formatClock;
import '../settings/screen_chrome.dart';
import 'countdown.dart';
import 'daily_top_three.dart';
import 'streak_repair_card.dart';
import 'streak_week.dart';

/// Daily challenge: today's board, the time left (or your time), the streak
/// week and today's top three.
class DailyScreen extends ConsumerWidget {
  const DailyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final daily = ref.watch(dailyProvider).value;
    final catalogue = ref.watch(catalogueProvider).value;
    final info = daily == null ? null : catalogue?.layouts[daily.layoutId];
    final haptics = ref.read(hapticsProvider);

    return JwPage(
      title: l.dailyTitle,
      onHaptic: haptics.selection,
      scrollFade: false,
      trailing: JwIconButton(
        icon: JwIcons.trophy,
        semanticLabel: l.dailyLeaderboard,
        onHaptic: haptics.selection,
        onPressed: () => context.push(AppRoutes.leaderboard),
      ),
      bottom: Padding(
        padding: EdgeInsets.fromLTRB(22, 4, 22, 18 + MediaQuery.paddingOf(context).bottom),
        child: JwButton.primary(
          label: (daily?.clearedToday ?? false) ? l.dailyPlayAgain : l.dailyPlay,
          expand: true,
          onHaptic: haptics.light,
          onPressed: daily == null ? null : () => context.push(AppRoutes.dailyPlay),
        ),
      ),
      child: JwSkeletonSwitcher(
        loading: daily == null || info == null,
        skeleton: const JwSkeletonPage(heights: [302, 142, 57]),
        // Fades under the header and above the fixed Play button instead
        // of cutting off at their edges.
        builder: (context) => JwScrollFade(
          top: 22,
          bottom: 28,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 26),
            children: [
              JwFadeUp(
                child: _BoardCard(daily: daily!, info: info!),
              ),
              const StreakRepairCard(),
              const SizedBox(height: 16),
              JwFadeUp(index: 1, child: StreakWeek(daily: daily)),
              const SizedBox(height: 16),
              const JwFadeUp(index: 2, child: _TopThree()),
            ],
          ),
        ),
      ),
    );
  }
}

class _BoardCard extends StatelessWidget {
  const _BoardCard({required this.daily, required this.info});

  final DailyStatus daily;
  final LayoutInfo info;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final date = DateTime.parse(daily.date);
    final day = latinDigits(
      '${DateFormat.EEEE(l.localeName).format(date)} · ${DateFormat.MMMMd(l.localeName).format(date)}',
    );
    final name = LayoutLabels.layoutName(l, info);
    return JwPanel(
      child: Column(
        children: [
          FittedBox(fit: BoxFit.scaleDown, child: JwTag(day)),
          const SizedBox(height: 18),
          SizedBox(
            height: 112,
            child: JwSilhouette(tiles: LayoutLabels.tiles(info), semanticLabel: name),
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(name, maxLines: 1, style: jw.text.display),
          ),
          Text(
            l.dailyMeta(info.tileCount, LayoutLabels.difficulty(l, info.difficulty)),
            textAlign: TextAlign.center,
            style: jw.text.body,
          ),
          const SizedBox(height: 12),
          if (daily.clearedToday)
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                JwIcon(JwIcons.clock, size: 19, color: jw.textPrimary),
                Text(l.dailyClearedIn(formatClock(daily.firstClearMs!)), style: jw.text.body),
                StarRow(
                  earned: daily.firstClearStars ?? 0,
                  size: 15,
                  semanticLabel: l.homeStarsSemantics(daily.firstClearStars ?? 0),
                ),
              ],
            )
          else
            DailyCountdown(
              builder: (context, left) => Semantics(
                label: '${l.dailyEndsIn} ${formatCountdown(left)}',
                excludeSemantics: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      JwIcon(JwIcons.clock, size: 19, color: jw.textPrimary),
                      const SizedBox(width: 10),
                      Text('${l.dailyEndsIn} ', style: jw.text.body),
                      RollingText(formatCountdown(left), style: jw.text.numM),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TopThree extends ConsumerWidget {
  const _TopThree();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final top = ref.watch(dailyTopThreeProvider);
    if (top.isLoading && (top.hasError || !top.hasValue)) {
      return const JwSkeletonScope(child: JwSkeletonBox(height: 57));
    }
    if (top.hasError) {
      final error = top.error;
      final offline = error is DailyTopThreeUnavailable && error.offline;
      return JwListGroup(
        children: [
          JwListRow(
            key: const ValueKey('daily-top-retry'),
            icon: JwIcons.trophy,
            title: offline ? l.commonOfflineTitle : l.leaderboardTitle,
            subtitle: offline ? l.leaderboardOfflineBody : l.authErrorUnknown,
            trailing: JwIcon(JwIcons.replay, color: context.jw.textMuted),
            onHaptic: ref.watch(hapticsProvider).selection,
            onTap: () => ref.invalidate(leaderboardProvider(LeaderboardKind.daily)),
          ),
        ],
      );
    }
    final rows = top.value ?? const <DailyTopEntry>[];
    return JwListGroup(
      children: [
        if (rows.isEmpty) JwListRow(icon: JwIcons.trophy, title: l.dailyBeFirst, subtitle: l.dailyBeFirstBody),
        for (final r in rows.take(3))
          JwListRow(
            leading: JwDisc(
              fill: JwFill.forRank(r.rank),
              child: Text(
                '${r.rank}',
                textScaler: TextScaler.noScaling,
                style: context.jw.text.title.copyWith(height: 1, color: context.jw.onFill(JwFill.forRank(r.rank))),
              ),
            ),
            title: r.name,
            value: formatClock(r.timeMs),
            semanticLabel: '${r.rank}, ${r.name}, ${formatClock(r.timeMs)}',
          ),
      ],
    );
  }
}
