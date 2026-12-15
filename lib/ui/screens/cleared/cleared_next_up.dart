import 'package:material_ui/material_ui.dart';

import '../../../data/models/catalogue.dart';
import '../../../data/models/progress.dart';
import '../../../data/models/unlocks.dart';
import '../../components/components.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/clay.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/widgets.dart';
import '../home/layout_labels.dart' show LayoutLabels;

/// The next chapter still locked and what opens it.
typedef NextUnlock = ({ChapterInfo chapter, int remaining});

/// What the cleared screen's "Next up" strip shows: the next chapter
/// unlock, today's daily and the streak (the three horizons: this session,
/// today, the days ahead). Any part may be missing.
class NextUpData {
  const NextUpData({this.unlock, this.daily});

  final NextUnlock? unlock;
  final DailyStatus? daily;

  int get streak => daily?.streak ?? 0;
  bool get isEmpty => unlock == null && daily == null;

  /// The first chapter (in collection order) that is still locked.
  static NextUnlock? nextUnlock(Catalogue catalogue, Map<String, LayoutProgress> progress) {
    for (final ch in catalogue.chapters) {
      final a = Unlocks.chapter(catalogue, ch.id, progress);
      if (a.locked && a.remaining > 0) return (chapter: ch, remaining: a.remaining);
    }
    return null;
  }

  static NextUpData from(Catalogue? catalogue, Map<String, LayoutProgress>? progress, DailyStatus? daily) =>
      NextUpData(
        unlock: catalogue == null || progress == null ? null : nextUnlock(catalogue, progress),
        daily: daily,
      );

  /// Height the strip takes at text scale 1 (the cleared screen fits its
  /// layout around it): the unlock line, the chip row (44 pt hit targets)
  /// and the gap between.
  double get height => (unlock != null ? 20.0 : 0) + (daily != null ? 44.0 : 0) + (unlock != null && daily != null ? 8 : 0);
}

/// "Clear 2 more Classics to open Creatures".
String nextUnlockLabel(AppLocalizations l, Catalogue catalogue, NextUnlock u) => switch (u.chapter.unlock) {
      UnlockChapterClears(:final chapterId) => () {
          final name = LayoutLabels.chapterName(l, catalogue.chapter(chapterId));
          return l.clearedNextUpUnlockChapter(u.remaining, LayoutLabels.singular(name), name, LayoutLabels.chapterName(l, u.chapter));
        }(),
      _ => l.clearedNextUpUnlockTotal(u.remaining, LayoutLabels.chapterName(l, u.chapter)),
    };

/// The cleared screen's compact "Next up" strip, under the result: the next
/// unlock as one muted line, then today's daily (a chip that opens it while
/// it is waiting) and the streak.
class ClearedNextUp extends StatelessWidget {
  const ClearedNextUp({super.key, required this.data, required this.catalogue, required this.onOpenDaily, this.onHaptic});

  final NextUpData data;
  final Catalogue? catalogue;
  final VoidCallback onOpenDaily;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final unlock = data.unlock;
    final daily = data.daily;
    final muted = jw.text.callout.copyWith(fontSize: 14, fontWeight: FontWeight.w600, color: jw.textMuted);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (unlock != null && catalogue != null)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              JwIcon(JwIcons.lock, size: 15, color: jw.textMuted),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  nextUnlockLabel(l, catalogue!, unlock),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: muted,
                ),
              ),
            ],
          ),
        if (unlock != null && daily != null) const SizedBox(height: 8),
        if (daily != null)
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              _DailyChip(done: daily.clearedToday, onTap: onOpenDaily, onHaptic: onHaptic),
              if (daily.streak > 0)
                CounterChip(
                  icon: JwIcons.flame,
                  fill: JwFill.coral,
                  value: '${daily.streak}',
                  label: l.statsDayStreak,
                ),
            ],
          ),
      ],
    );
  }
}

/// Today's daily: "Daily done" with a check, or a pressable "Today's daily"
/// chip that opens the daily screen.
class _DailyChip extends StatelessWidget {
  const _DailyChip({required this.done, required this.onTap, this.onHaptic});

  final bool done;
  final VoidCallback onTap;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    const h = CounterChip.height;
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Transform.translate(
          offset: const Offset(0, -1.5),
          child: IconBadge(icon: done ? JwIcons.check : JwIcons.cal, fill: done ? JwFill.mint : JwFill.sky),
        ),
        const SizedBox(width: 9),
        Text(
          done ? l.clearedNextUpDailyDone : l.clearedNextUpDaily,
          style: jw.text.callout.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        if (!done) ...[
          const SizedBox(width: 4),
          JwIcon(JwIcons.chev, size: 15, color: jw.textMuted),
        ],
      ],
    );
    if (done) {
      return Semantics(
        label: l.clearedNextUpDailyDone,
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: jw.clay(ClayLevel.chip, radius: h / 2),
          child: SizedBox(
            height: h,
            child: Padding(padding: const EdgeInsetsDirectional.only(start: 4, end: 14), child: row),
          ),
        ),
      );
    }
    return ClayPressable(
      decoration: jw.clay(ClayLevel.chip, radius: h / 2),
      onTap: onTap,
      onHaptic: onHaptic,
      semanticLabel: l.dailyPlay,
      height: h,
      padding: const EdgeInsetsDirectional.only(start: 4, end: 10),
      child: row,
    );
  }
}
