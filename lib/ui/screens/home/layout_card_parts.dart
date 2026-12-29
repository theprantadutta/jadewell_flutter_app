import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/catalogue.dart';
import '../../../data/models/progress.dart';
import '../../../data/models/unlocks.dart';
import '../../../state/platform_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/widgets.dart';
import 'layout_labels.dart';
import 'unlock_sheet.dart';

/// Why a layout is locked, in one line ("Clear 1 more Classic").
String layoutLockLabel(
  AppLocalizations l,
  Catalogue c,
  ChapterInfo ch,
  LayoutAccess a,
  Map<String, LayoutProgress> progress,
) {
  if (a.reason == LockReason.chapterLocked) return _chapterLockLabel(l, c, ch, a.remaining);
  final clearedHere = Unlocks.chapterClears(c, ch.id, progress);
  if (clearedHere == 0 && a.remaining == 1) {
    return l.homeLockedClearFirst(LayoutLabels.layoutName(l, c.layout(ch.layoutIds.first)));
  }
  final name = LayoutLabels.chapterName(l, ch);
  return l.homeLockedClearMore(a.remaining, LayoutLabels.singular(name), name);
}

String _chapterLockLabel(AppLocalizations l, Catalogue c, ChapterInfo ch, int remaining) => switch (ch.unlock) {
  UnlockTotalClears(:final count) => l.homeUnlocksAtClears(count),
  UnlockChapterClears(:final chapterId) => () {
    final name = LayoutLabels.chapterName(l, c.chapter(chapterId));
    return l.homeLockedChapterClears(remaining, LayoutLabels.singular(name), name);
  }(),
  UnlockAlways() => '',
};

/// "4 layouts · unlocks at 8 clears" for a chapter that opens by total clears.
String lockedChapterCaption(AppLocalizations l, ChapterInfo ch) => switch (ch.unlock) {
  UnlockTotalClears(count: final clears) =>
    '${l.homeChapterLayouts(ch.layoutIds.length)} · ${l.homeChapterUnlocksAt(clears)}',
  _ => l.homeChapterLayouts(ch.layoutIds.length),
};

/// A layout on a floating panel: its shape, name, size and how the player
/// stands on it (best time and stars, a board under way, new, or locked).
/// [compact] is Home's smaller card.
///
/// Tapping opens the board, or the unlock offer when it is locked.
class LayoutCard extends ConsumerWidget {
  LayoutCard({
    required this.info,
    required this.progress,
    required this.access,
    required this.lockLabel,
    this.compact = false,
  }) : super(key: ValueKey('layout-card-${info.id}'));

  final LayoutInfo info;
  final LayoutProgress? progress;
  final LayoutAccess access;
  final String lockLabel;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final name = LayoutLabels.layoutName(l, info);
    final (state, stateLabel) = _state(jw, l);
    final mini = SizedBox(
      width: compact ? 51 : 76,
      height: compact ? 51 : 80,
      child: JwSilhouette(tiles: LayoutLabels.tiles(info), locked: access.locked),
    );
    final card = ClayPressable(
      decoration: jw.panelBox(),
      width: double.infinity,
      onHaptic: ref.read(hapticsProvider).selection,
      onTap: access.locked
          ? () => showUnlockLayoutSheet(context, ref, info)
          : () => context.push(AppRoutes.game(info.id)),
      semanticLabel: [name, LayoutLabels.meta(l, info), if (stateLabel.isNotEmpty) stateLabel].join(', '),
      padding: EdgeInsets.fromLTRB(12, compact ? 20 : 22, 12, compact ? 19 : 20),
      child: Column(
        // Cards in a row share the tallest one's height; keep each one's
        // content centred in it.
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          mini,
          SizedBox(height: compact ? 12 : 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(name, maxLines: 1, style: compact ? jw.text.title.copyWith(fontSize: 18) : jw.text.h2),
          ),
          const SizedBox(height: 2),
          if (!compact || state == null)
            Text(
              l.homeTilesCount(info.tileCount),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: jw.text.callout.copyWith(color: jw.textMuted),
            ),
          if (state != null) ...[if (!compact) const SizedBox(height: 7), state],
        ],
      ),
    );
    // Opening a locked board (a video, or enough clears) is a win: the card
    // swells once as its shape fills in.
    return JwPulse(on: !access.locked, child: card);
  }

  (Widget?, String) _state(JwTheme jw, AppLocalizations l) {
    final p = progress;
    final line = jw.text.callout;
    if (access.locked) {
      return (
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            JwIcon(JwIcons.lock, size: 15, color: jw.textMuted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                lockLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: line.copyWith(color: jw.textMuted, height: 1.2),
              ),
            ),
          ],
        ),
        '${l.homeLocked}, $lockLabel',
      );
    }
    if (p != null && p.hasSavedGame && (p.savedFraction ?? 0) <= 0) {
      // Saved after a hint or shuffle but no pair matched yet: a 0% bar
      // reads as broken, so just say it's under way.
      return (Text(l.homeInProgress, style: line.copyWith(color: jw.accent)), l.homeInProgress);
    }
    if (p != null && p.hasSavedGame) {
      // At least 1% once anything is matched (1 pair of 144 rounds to 1%).
      final pct = '${((p.savedFraction ?? 0) * 100).ceil().clamp(1, 99)}%';
      return (
        Row(
          children: [
            Expanded(child: JwProgressTrack(value: p.savedFraction ?? 0)),
            const SizedBox(width: 9),
            Text(pct, style: jw.text.numM.copyWith(fontSize: 14)),
          ],
        ),
        '${l.homeResume} $pct',
      );
    }
    if (p != null && p.cleared) {
      final best = p.bestTimeMs == null ? '' : formatClock(p.bestTimeMs!);
      final stars = '${l.homeBest} $best, ${l.homeStarsSemantics(p.bestStars)}';
      // Home's cards stay as short as the others; the collection has the times.
      if (compact) return (StarRow(earned: p.bestStars), stars);
      return (
        Column(
          children: [
            Text(l.clearedBest(best), maxLines: 1, style: jw.text.body),
            const SizedBox(height: 5),
            StarRow(earned: p.bestStars),
          ],
        ),
        stars,
      );
    }
    if (access.isNew && !compact) return (Text(l.homeNew, style: jw.text.body.copyWith(color: jw.accent)), l.homeNew);
    return (null, access.isNew ? l.homeNew : '');
  }
}

/// [children] in [columns] columns. Each row is as tall as its tallest card,
/// so no card clips its state at any text size.
class CardGrid extends StatelessWidget {
  const CardGrid({super.key, required this.columns, required this.children, this.gap = 12});

  final int columns;
  final double gap;
  final List<Widget> children;

  /// Chapters hold 4 layouts: 2 or 4 columns, never 3 (which strands one card).
  static int columnsFor(double width) => width >= 700 ? 4 : 2;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var start = 0; start < children.length; start += columns) ...[
        if (start > 0) SizedBox(height: gap),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) SizedBox(width: gap),
                Expanded(child: start + c < children.length ? children[start + c] : const SizedBox.shrink()),
              ],
            ],
          ),
        ),
      ],
    ],
  );
}
