import 'package:material_ui/material_ui.dart';

import '../../../data/models/catalogue.dart';
import '../../../data/models/progress.dart';
import '../../../data/models/unlocks.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../widgets/widgets.dart';
import '../home/layout_labels.dart' show LayoutLabels;

/// The next chapter still locked and what opens it.
typedef NextUnlock = ({ChapterInfo chapter, int remaining});

/// What waits after a clear: the next chapter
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
      NextUpData(unlock: catalogue == null || progress == null ? null : nextUnlock(catalogue, progress), daily: daily);
}

/// "Clear 2 more Classics to open Creatures".
String nextUnlockLabel(AppLocalizations l, Catalogue catalogue, NextUnlock u) => switch (u.chapter.unlock) {
  UnlockChapterClears(:final chapterId) => () {
    final name = LayoutLabels.chapterName(l, catalogue.chapter(chapterId));
    return l.clearedNextUpUnlockChapter(
      u.remaining,
      LayoutLabels.singular(name),
      name,
      LayoutLabels.chapterName(l, u.chapter),
    );
  }(),
  _ => l.clearedNextUpUnlockTotal(u.remaining, LayoutLabels.chapterName(l, u.chapter)),
};

/// Today's daily under a classic clear: "Daily done", or a row that opens it
/// while it is waiting. The streak shows under it.
class ClearedDailyRow extends StatelessWidget {
  const ClearedDailyRow({super.key, required this.done, required this.streak, required this.onTap, this.onHaptic});

  final bool done;
  final int streak;
  final VoidCallback onTap;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return JwListRow(
      icon: done ? JwIcons.check : JwIcons.cal,
      title: done ? l.clearedNextUpDailyDone : l.clearedNextUpDaily,
      subtitle: streak > 0 ? l.homeDailyStreak(streak) : null,
      chevron: !done,
      onHaptic: onHaptic,
      onTap: done ? null : onTap,
    );
  }
}
