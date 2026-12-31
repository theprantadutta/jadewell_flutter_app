import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/catalogue.dart';
import '../../../data/models/progress.dart';
import '../../../data/models/unlocks.dart';
import '../../../state/platform_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../theme/jw_tokens.dart';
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
  late final _pages = PageController(initialPage: _at(widget.chapterId));

  /// The page a tapped tab is on its way to: the ones it passes don't count.
  int? _going;

  int _at(String id) => widget.catalogue.chapters.indexWhere((c) => c.id == id);

  @override
  void didUpdateWidget(CollectionView old) {
    super.didUpdateWidget(old);
    final to = _at(widget.chapterId);
    if (old.chapterId == widget.chapterId || !_pages.hasClients || _pages.page?.round() == to) return;
    if (JwReduceMotion.of(context)) {
      _pages.jumpToPage(to);
      return;
    }
    _going = to;
    _pages.animateToPage(to, duration: JwMotion.gentle, curve: JwMotion.easeOutSoft).whenComplete(() {
      if (_going == to) _going = null;
    });
  }

  void _onPage(int page) {
    if (_going != null && _going != page) return;
    final id = widget.catalogue.chapters[page].id;
    if (id == widget.chapterId) return;
    ref.read(hapticsProvider).selection();
    widget.onChapter(id);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final chapters = widget.catalogue.chapters;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
          child: JwSegmented<String>(
            segments: {for (final c in chapters) c.id: LayoutLabels.chapterName(l, c)},
            selected: widget.chapterId,
            onHaptic: ref.read(hapticsProvider).selection,
            onChanged: widget.onChapter,
          ),
        ),
        Expanded(
          // Motion: the page follows the finger from chapter to chapter; a
          // tapped tab slides there (360 ms). Reduce motion: it jumps.
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (n) {
              // A finger on the pages takes over from a tapped tab's slide.
              if (n.depth == 0 && n.dragDetails != null) _going = null;
              return false;
            },
            child: PageView.builder(
              controller: _pages,
              itemCount: chapters.length,
              onPageChanged: _onPage,
              itemBuilder: _page,
            ),
          ),
        ),
      ],
    );
  }

  Widget _page(BuildContext context, int at) {
    final l = AppLocalizations.of(context);
    final catalogue = widget.catalogue, progress = widget.progress;
    final haptic = ref.read(hapticsProvider).selection;
    final chapters = catalogue.chapters;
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

    return LayoutBuilder(
      builder: (context, box) => JwScrollFade(
        top: 18,
        child: SingleChildScrollView(
          key: PageStorageKey('chapter-${chapter.id}'),
          padding: EdgeInsets.fromLTRB(22, 20, 22, 28 + MediaQuery.paddingOf(context).bottom),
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
