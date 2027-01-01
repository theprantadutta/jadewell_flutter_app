import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/catalogue.dart';
import '../../../data/models/progress.dart';
import '../../../data/models/unlocks.dart';
import '../../../state/data_providers.dart';
import '../../../state/platform_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../theme/jw_tablet_scale.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/fit_middle.dart';
import '../../widgets/skeleton/jw_skeleton.dart';
import '../../widgets/widgets.dart';
import '../daily/countdown.dart';
import '../settings/screen_chrome.dart' show JwHeader;
import 'collection_view.dart';
import 'home_prompt_queue.dart';
import 'layout_labels.dart';

/// Home, every way to play at a glance: the next board over the koi pond (or
/// the one under way), today's daily and the chapters. A chapter, or "All
/// layouts", opens the collection in place (back returns). On a first run the
/// pond offers the starter board. Opens the
/// daily-reminder primer at a calm moment, after any app-update offer
/// ([HomePromptQueue]).
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.collection = false});

  /// Start on the collection (`/home?view=collection`).
  final bool collection;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late bool _collection = widget.collection;

  /// The collection's tab; null = the chapter in progress.
  String? _chapter;

  @override
  void initState() {
    super.initState();
    // Statistics opens from here: its numbers are read ahead, so the screen
    // shows them at once instead of a placeholder first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.listenManual(statsProvider, (_, _) {});
    });
  }

  @override
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    if (old.collection != widget.collection) _collection = widget.collection;
  }

  void _open(bool collection, {String? chapter}) => setState(() {
    _collection = collection;
    _chapter = chapter;
  });

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final catalogue = ref.watch(catalogueProvider).value;
    final progress = ref.watch(progressProvider).value;
    final loading = catalogue == null || progress == null;
    final reduce = JwReduceMotion.of(context);

    Widget page(BuildContext context) {
      // The chapter in progress: the first open one still to finish.
      final chapters = catalogue!.chapters;
      final open = chapters.where((c) {
        final a = Unlocks.chapter(catalogue, c.id, progress!);
        return !a.locked && a.cleared < a.total;
      });
      final current = open.isEmpty ? chapters.first : open.first;
      return _collection
          ? CollectionView(
              catalogue: catalogue,
              progress: progress!,
              chapterId: _chapter ?? current.id,
              onChapter: (id) => setState(() => _chapter = id),
            )
          : _HomeView(
              catalogue: catalogue,
              progress: progress!,
              onChapter: (id) => _open(true, chapter: id),
            );
    }

    // Motion: the collection rises 24 pt over the fading home page (300 ms),
    // and sinks back the way it came. Reduce motion: a short cross-fade.
    final body = AnimatedSwitcher(
      duration: Duration(milliseconds: reduce ? 150 : 300),
      reverseDuration: Duration(milliseconds: reduce ? 150 : 180),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (child, previous) => Stack(fit: StackFit.expand, children: [...previous, ?child]),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: reduce || child.key != const ValueKey('collection')
            ? child
            : AnimatedBuilder(
                animation: animation,
                child: child,
                builder: (_, c) => Transform.translate(offset: Offset(0, 24 * (1 - animation.value)), child: c),
              ),
      ),
      child: Column(
        key: ValueKey(_collection ? 'collection' : 'home'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_collection) JwHeader(title: l.clearedCollection, onBack: () => _open(false)) else const _HomeBar(),
          Expanded(
            child: JwSkeletonSwitcher(
              loading: loading,
              skeleton: JwSkeletonPage(semanticLabel: l.commonLoading),
              builder: page,
            ),
          ),
        ],
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: jw.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: PopScope(
        canPop: !_collection,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _open(false);
        },
        child: HomePromptQueue(
          child: Scaffold(
            backgroundColor: jw.surface,
            body: PondBackground(
              decor: _collection || loading ? PondDecor.page : PondDecor.water,
              child: DefaultTextStyle(
                style: jw.text.body,
                child: SafeArea(bottom: false, child: JwContentWidth(maxWidth: 760, child: body)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Jadewell" with Statistics and Settings.
class _HomeBar extends ConsumerWidget {
  const _HomeBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final haptic = ref.read(hapticsProvider).selection;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(22, 8, 19.5, 0),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text('Jadewell', maxLines: 1, style: context.jw.text.brand),
              ),
            ),
          ),
          JwIconButton(
            icon: JwIcons.chart,
            semanticLabel: l.homeStatistics,
            onHaptic: haptic,
            onPressed: () => context.push(AppRoutes.stats),
          ),
          const SizedBox(width: 5),
          JwIconButton(
            icon: JwIcons.gear,
            semanticLabel: l.homeSettings,
            onHaptic: haptic,
            onPressed: () => context.push(AppRoutes.settings),
          ),
        ],
      ),
    );
  }
}

class _HomeView extends ConsumerWidget {
  const _HomeView({required this.catalogue, required this.progress, required this.onChapter});

  final Catalogue catalogue;
  final Map<String, LayoutProgress> progress;

  /// Opens the collection there; null = the chapter in progress.
  final ValueChanged<String?> onChapter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    // The warm-up board to offer: the first one not cleared yet, else the last.
    final starter = catalogue.currentStarter((id) => progress[id]?.cleared ?? false);
    // First run: nothing played but (maybe) an unfinished starter board. A
    // new player starts on the starter board straight from the splash; one
    // who left it comes back here to "Start here" on it.
    final firstRun =
        !(progress[starter?.id]?.cleared ?? false) &&
        progress.entries.every(
          (e) => e.key == starter?.id || (!e.value.cleared && !e.value.hasSavedGame && e.value.lastPlayedAt == null),
        );

    return LayoutBuilder(
      builder: (context, box) {
        final roomy = box.maxHeight > 620;
        final padding = EdgeInsets.only(
          top: roomy ? 18 : 8,
          bottom: (roomy ? 24 : 14) + MediaQuery.paddingOf(context).bottom,
        );
        // The koi give way so everything shows without scrolling.
        final height = box.maxHeight - padding.vertical;
        final modes = JwFadeUp(
          index: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DailyCard(catalogue: catalogue),
                SizedBox(height: roomy ? 8 : 2),
                Row(
                  children: [
                    Expanded(
                      child: Semantics(header: true, child: Text(l.clearedCollection, style: context.jw.text.h2)),
                    ),
                    const SizedBox(width: 12),
                    _AllLayouts(onTap: () => onChapter(null)),
                  ],
                ),
                const SizedBox(height: 3),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, c) in catalogue.chapters.indexed) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: _ChapterCard(
                            catalogue: catalogue,
                            progress: progress,
                            chapter: c,
                            picture: JwTabletScale.isTablet(context) ? 72 : (box.maxHeight > 700 ? 64 : 46),
                            onTap: () => onChapter(c.id),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
        final next = nextBoard(catalogue, progress);
        final saved = progress[next.id]?.savedFraction;
        return JwScrollFade(
          top: 18,
          child: SingleChildScrollView(
            padding: padding,
            child: firstRun
                ? _StartHere(info: starter ?? catalogue.chapterLayouts.first, height: height, cards: modes)
                : _PondHero(
                    tag: _groupName(l, next),
                    title: LayoutLabels.layoutName(l, next),
                    meta: [
                      if (saved != null && saved > 0) '${(saved * 100).ceil().clamp(1, 99)}%',
                      LayoutLabels.meta(l, next),
                    ].join(' · '),
                    action: saved == null ? l.homePlay : l.homeResume,
                    onPlay: () => context.push(AppRoutes.game(next.id)),
                    height: height,
                    cards: modes,
                  ),
          ),
        );
      },
    );
  }

  String _groupName(AppLocalizations l, LayoutInfo info) => LayoutLabels.chapterName(
    l,
    catalogue.isStarter(info.id) ? catalogue.starter! : catalogue.chapter(info.chapterId),
  );
}

/// The board the big button plays: the last one left unfinished, else the
/// first open one not cleared yet, else (all cleared) the one played longest
/// ago. Dailies have their own card.
LayoutInfo nextBoard(Catalogue c, Map<String, LayoutProgress> progress) {
  final boards = [...?c.starter?.layoutIds.map(c.layout), ...c.chapterLayouts];
  int played(LayoutInfo i) => progress[i.id]?.lastPlayedAt?.millisecondsSinceEpoch ?? 0;
  final saved = [
    for (final b in boards)
      if (progress[b.id]?.hasSavedGame ?? false) b,
  ];
  if (saved.isNotEmpty) return saved.reduce((a, b) => played(b) > played(a) ? b : a);
  for (final b in c.chapterLayouts) {
    if (!(progress[b.id]?.cleared ?? false) && !Unlocks.layout(c, b.id, progress).locked) return b;
  }
  final open = c.chapterLayouts.where((b) => !Unlocks.layout(c, b.id, progress).locked);
  return open.reduce((a, b) => played(b) < played(a) ? b : a);
}

/// One chapter: its next board's shape, its name and how far along it is.
class _ChapterCard extends ConsumerWidget {
  const _ChapterCard({
    required this.catalogue,
    required this.progress,
    required this.chapter,
    required this.picture,
    required this.onTap,
  });

  final Catalogue catalogue;
  final Map<String, LayoutProgress> progress;
  final ChapterInfo chapter;

  /// The shape's size.
  final double picture;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final access = Unlocks.chapter(catalogue, chapter.id, progress);
    final id = chapter.layoutIds.firstWhere(
      (id) => !(progress[id]?.cleared ?? false),
      orElse: () => chapter.layoutIds.first,
    );
    final name = LayoutLabels.chapterName(l, chapter);
    final count = '${access.cleared} / ${access.total}';
    return ClayPressable(
      key: ValueKey('chapter-card-${chapter.id}'),
      decoration: jw.panelBox(),
      width: double.infinity,
      onHaptic: ref.read(hapticsProvider).selection,
      onTap: onTap,
      semanticLabel: [
        name,
        if (access.locked) l.homeLocked,
        l.homeLayoutsCleared(access.cleared, access.total),
      ].join(', '),
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 13),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox.square(
            dimension: picture,
            child: JwSilhouette(tiles: LayoutLabels.tiles(catalogue.layout(id)), locked: access.locked),
          ),
          const SizedBox(height: 9),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(name, maxLines: 1, style: jw.text.title),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (access.locked || access.cleared == access.total) ...[
                  JwIcon(access.locked ? JwIcons.lock : JwIcons.check, size: 14, color: jw.textMuted),
                  const SizedBox(width: 5),
                ],
                Text(count, style: jw.text.callout.copyWith(color: jw.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AllLayouts extends ConsumerWidget {
  const _AllLayouts({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jw = context.jw;
    final label = AppLocalizations.of(context).homeAllLayouts;
    void tap() {
      ref.read(hapticsProvider).selection();
      onTap();
    }

    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: tap,
      child: JwPressFade(
        onTap: tap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kJwMinHitTarget),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: jw.text.body),
              const SizedBox(width: 10),
              JwIcon(JwIcons.chev, size: 17, color: jw.textPrimary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Today's daily: its board and streak until it is cleared, then the time it
/// took and when the next one comes.
class _DailyCard extends ConsumerWidget {
  const _DailyCard({required this.catalogue});

  final Catalogue catalogue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final daily = ref.watch(dailyProvider).value;
    final info = daily == null ? null : catalogue.layouts[daily.layoutId];
    if (daily == null || info == null) return const JwSkeletonScope(child: JwSkeletonBox(height: 62));
    final done = daily.clearedToday;
    final name = LayoutLabels.layoutName(l, info);
    final streak = daily.streak > 0 ? l.homeDailyStreak(daily.streak) : null;
    return DailyCountdown(
      builder: (context, left) {
        final time = formatCountdown(left);
        final state = done ? l.dailyClearedIn(formatClock(daily.firstClearMs!)) : name;
        final when = done ? l.homeDailyNextIn(time) : '${l.dailyEndsIn} $time';
        return JwListGroup(
          children: [
            JwListRow(
              key: const ValueKey('home-daily'),
              leading: done
                  ? const JwDisc(icon: JwIcons.check)
                  : JwDisc(
                      child: SizedBox.square(dimension: 26, child: JwSilhouette(tiles: LayoutLabels.tiles(info))),
                    ),
              title: l.homeDailyPuzzle,
              // The check says it is cleared; the time alone keeps this one line.
              subtitle: '${done ? formatClock(daily.firstClearMs!) : state} · $when',
              subtitleOneLine: true,
              subtitleShort: when,
              trailing: streak == null
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        JwIcon(JwIcons.flame, size: 18, color: jw.textPrimary),
                        const SizedBox(width: 4),
                        Text('${daily.streak}', style: jw.text.numM),
                      ],
                    ),
              chevron: true,
              // The seconds stay out of it: they would be read again and again.
              semanticLabel: [l.homeDailyPuzzle, if (done) name, state, ?streak].join(', '),
              onHaptic: ref.read(hapticsProvider).selection,
              onTap: () => context.push(AppRoutes.daily),
            ),
          ],
        );
      },
    );
  }
}

/// First run: the starter board over the pond.
class _StartHere extends StatelessWidget {
  const _StartHere({required this.info, required this.height, required this.cards});

  final LayoutInfo info;
  final double height;
  final Widget cards;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return _PondHero(
      tag: l.homeStartHere,
      title: LayoutLabels.layoutName(l, info),
      meta: l.homeFirstBoardMeta(info.tileCount),
      action: l.homePlayFirstBoard,
      onPlay: () => context.push(AppRoutes.game(info.id)),
      height: height,
      cards: cards,
    );
  }
}

/// The board on offer, the two koi and the button that starts it.
class _PondHero extends ConsumerWidget {
  const _PondHero({
    required this.tag,
    required this.title,
    required this.meta,
    required this.action,
    required this.onPlay,
    required this.height,
    required this.cards,
  });

  final String tag, title, meta, action;
  final VoidCallback onPlay;

  /// The room for the whole page, [cards] included.
  final double height;
  final Widget cards;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jw = context.jw;
    return FitMiddle(
      height: height,
      minMiddle: 130,
      top: JwFadeUp(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            children: [
              FittedBox(fit: BoxFit.scaleDown, child: JwTag(tag)),
              const SizedBox(height: 13),
              Semantics(
                header: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(title, maxLines: 1, style: jw.text.display),
                ),
              ),
              const SizedBox(height: 4),
              Text(meta, textAlign: TextAlign.center, style: jw.text.body),
            ],
          ),
        ),
      ),
      middle: JwFadeUp(
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            // Smaller on a tablet, so the cards under the pond stay in view.
            constraints: BoxConstraints(maxWidth: JwTabletScale.isTablet(context) ? 420 : 520),
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                const Padding(padding: EdgeInsets.only(bottom: 35), child: KoiScene()),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 205),
                  child: JwButton.primary(label: action, onHaptic: ref.read(hapticsProvider).light, onPressed: onPlay),
                ),
              ],
            ),
          ),
        ),
      ),
      bottom: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const SizedBox(height: 16), cards]),
    );
  }
}
