import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/catalogue.dart';
import '../../../data/models/progress.dart';
import '../../../data/models/unlocks.dart';
import '../../../state/platform_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../widgets/skeleton/jw_skeleton.dart';
import '../../widgets/widgets.dart';
import 'layout_card_parts.dart';
import 'layout_labels.dart';

/// Every layout, one chapter per tab: boards cleared and stars, the cards,
/// the warm-up board (with the first chapter) and a way on to the next
/// chapter. Shown inside Home (`HomeScreen`).
class CollectionView extends ConsumerStatefulWidget {
  const CollectionView({
    super.key,
    required this.catalogue,
    required this.progress,
    required this.chapterId,
    required this.onChapter,
  });

  final Catalogue catalogue;
  final Map<String, LayoutProgress> progress;
  final String chapterId;
  final ValueChanged<String> onChapter;

  @override
  ConsumerState<CollectionView> createState() => _CollectionViewState();
}

class _CollectionViewState extends ConsumerState<CollectionView> {
  final _scroll = ScrollController();

  /// Which way the last tab change went: 1 forward, -1 back, 0 none yet.
  int _way = 0;

  @override
  void didUpdateWidget(CollectionView old) {
    super.didUpdateWidget(old);
    if (old.chapterId == widget.chapterId) return;
    int at(String id) => widget.catalogue.chapters.indexWhere((c) => c.id == id);
    _way = at(widget.chapterId) > at(old.chapterId) ? 1 : -1;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final catalogue = widget.catalogue, progress = widget.progress;
    final haptic = ref.read(hapticsProvider).selection;
    final chapters = catalogue.chapters;
    final at = chapters.indexWhere((c) => c.id == widget.chapterId);
    final chapter = chapters[at];
    final next = at + 1 < chapters.length ? chapters[at + 1] : null;
    final access = Unlocks.chapter(catalogue, chapter.id, progress);
    final layouts = [for (final id in chapter.layoutIds) catalogue.layout(id)];
    final stars = layouts.fold<int>(0, (a, i) => a + (progress[i.id]?.bestStars ?? 0));
    // A chapter that opens by total clears says so above its cards, until one
    // of them was opened with a video.
    final waiting =
        access.locked &&
        chapter.unlock is UnlockTotalClears &&
        !layouts.any((i) => progress[i.id]?.adUnlocked ?? false);
    final starter = at == 0 ? catalogue.currentStarter((id) => progress[id]?.cleared ?? false) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
          child: JwSegmented<String>(
            segments: {for (final c in chapters) c.id: LayoutLabels.chapterName(l, c)},
            selected: chapter.id,
            onHaptic: haptic,
            onChanged: widget.onChapter,
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => JwScrollFade(
              top: 18,
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(22, 20, 22, 28 + MediaQuery.paddingOf(context).bottom),
                // Motion: the tab's indicator leads and the chapter's page
                // follows from the same side, as one, slowing into place
                // (400 ms). Reduce motion: a fade.
                child: JwFadeUp(
                  key: ValueKey(chapter.id),
                  from: _way == 0
                      ? const Offset(0, 14)
                      : Offset(Directionality.of(context) == TextDirection.rtl ? -24.0 * _way : 24.0 * _way, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (waiting)
                        _WaitingChapter(chapter: chapter)
                      else
                        JwMetrics(
                          items: [
                            (value: '${access.cleared} / ${access.total}', label: l.statsBoardsCleared, child: null),
                            (value: '$stars / ${layouts.length * 3}', label: l.homeStarsLabel, child: null),
                          ],
                        ),
                      const SizedBox(height: 17),
                      CardGrid(
                        columns: CardGrid.columnsFor(box.maxWidth),
                        children: [
                          for (final info in layouts)
                            () {
                              final a = Unlocks.layout(catalogue, info.id, progress);
                              return LayoutCard(
                                info: info,
                                progress: progress[info.id],
                                access: a,
                                lockLabel: a.locked ? layoutLockLabel(l, catalogue, chapter, a, progress) : '',
                              );
                            }(),
                        ],
                      ),
                      if (starter != null) ...[
                        const SizedBox(height: 12),
                        _WarmUpRow(
                          name: LayoutLabels.chapterName(l, catalogue.starter!),
                          info: starter,
                          progress: progress[starter.id],
                        ),
                      ],
                      if (next != null) ...[
                        const SizedBox(height: 16),
                        JwButton.primary(
                          label: l.homeExploreChapter(LayoutLabels.chapterName(l, next)),
                          expand: true,
                          onHaptic: haptic,
                          onPressed: () => widget.onChapter(next.id),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A chapter that opens by total clears: "4 layouts · unlocks at 8 clears".
class _WaitingChapter extends StatelessWidget {
  const _WaitingChapter({required this.chapter});

  final ChapterInfo chapter;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return JwListGroup(
      key: ValueKey('locked-chapter-${chapter.id}'),
      children: [
        JwListRow(
          icon: JwIcons.lock,
          title: LayoutLabels.chapterName(l, chapter),
          subtitle: lockedChapterCaption(l, chapter),
        ),
      ],
    );
  }
}

/// The starter board, always open and outside the chapters: "Warm-up", its
/// size or best time and stars.
class _WarmUpRow extends ConsumerWidget {
  const _WarmUpRow({required this.name, required this.info, required this.progress});

  final String name;
  final LayoutInfo info;
  final LayoutProgress? progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final p = progress;
    final cleared = p?.cleared ?? false;
    final best = cleared && p!.bestTimeMs != null ? formatClock(p.bestTimeMs!) : null;
    final meta = l.homeWarmUpMeta(LayoutLabels.layoutName(l, info), info.tileCount);
    return JwListGroup(
      children: [
        JwListRow(
          key: const ValueKey('warmup-row'),
          leading: SizedBox.square(dimension: 40, child: JwSilhouette(tiles: LayoutLabels.tiles(info))),
          title: name,
          subtitle: best == null ? meta : '${LayoutLabels.layoutName(l, info)} · ${l.homeBest} $best',
          trailing: cleared ? StarRow(earned: p!.bestStars) : null,
          chevron: true,
          semanticLabel: [
            name,
            meta,
            if (best != null) '${l.homeBest} $best, ${l.homeStarsSemantics(p!.bestStars)}',
          ].join(', '),
          onHaptic: ref.read(hapticsProvider).selection,
          onTap: () => context.push(AppRoutes.game(info.id)),
        ),
      ],
    );
  }
}
