import 'package:flutter/services.dart';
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
import '../../theme/jw_tablet_scale.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/skeleton/jw_skeleton.dart';
import '../../widgets/widgets.dart';
import '../daily/countdown.dart';
import '../settings/screen_chrome.dart' show JwHeader;
import 'collection_view.dart';
import 'home_prompt_queue.dart';
import 'layout_card_parts.dart';
import 'layout_labels.dart';

/// Home: today's daily over the koi pond, the streak and the chapter in
/// progress; "All layouts" opens the whole collection in place (back returns).
/// On a first run the pond offers the starter board instead. Opens the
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
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    if (old.collection != widget.collection) _collection = widget.collection;
  }

  void _open(bool collection) => setState(() => _collection = collection);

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
          : _HomeView(catalogue: catalogue, progress: progress!, chapter: current, onAllLayouts: () => _open(true));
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
  const _HomeView({required this.catalogue, required this.progress, required this.chapter, required this.onAllLayouts});

  final Catalogue catalogue;
  final Map<String, LayoutProgress> progress;
  final ChapterInfo chapter;
  final VoidCallback onAllLayouts;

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
        final columns = CardGrid.columnsFor(box.maxWidth);
        // The next boards of the chapter, from the first one not cleared.
        final ids = chapter.layoutIds;
        final first = ids.indexWhere((id) => !(progress[id]?.cleared ?? false));
        final from = (first < 0 ? 0 : first).clamp(0, (ids.length - columns).clamp(0, ids.length));
        final shown = ids.skip(from).take(columns);
        return JwScrollFade(
          top: 18,
          child: SingleChildScrollView(
            padding: EdgeInsets.only(top: 22, bottom: 32 + MediaQuery.paddingOf(context).bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                JwFadeUp(
                  child: firstRun
                      ? _StartHere(info: starter ?? catalogue.chapterLayouts.first)
                      : _Daily(catalogue: catalogue),
                ),
                JwFadeUp(
                  index: 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: Text(LayoutLabels.chapterName(l, chapter), style: context.jw.text.h2),
                              ),
                            ),
                            const SizedBox(width: 12),
                            _AllLayouts(onTap: onAllLayouts),
                          ],
                        ),
                        const SizedBox(height: 3),
                        CardGrid(
                          columns: columns,
                          gap: 10,
                          children: [
                            for (final id in shown)
                              () {
                                final a = Unlocks.layout(catalogue, id, progress);
                                return LayoutCard(
                                  info: catalogue.layout(id),
                                  progress: progress[id],
                                  access: a,
                                  lockLabel: a.locked ? layoutLockLabel(l, catalogue, chapter, a, progress) : '',
                                  // A tablet has the height for the full card.
                                  compact: !JwTabletScale.isTablet(context),
                                );
                              }(),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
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

/// Today's daily over the pond.
class _Daily extends ConsumerWidget {
  const _Daily({required this.catalogue});

  final Catalogue catalogue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final daily = ref.watch(dailyProvider).value;
    final info = daily == null ? null : catalogue.layouts[daily.layoutId];
    if (daily == null || info == null) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(22, 0, 22, 24),
        child: JwSkeletonScope(child: JwSkeletonBox(height: 400)),
      );
    }
    final date = latinDigits(DateFormat.MMMEd(l.localeName).format(DateTime.parse(daily.date)));
    return _PondHero(
      tag: '${l.homeDailyPuzzle}  /  $date',
      title: LayoutLabels.layoutName(l, info),
      meta: LayoutLabels.meta(l, info),
      action: l.homePlayDaily,
      onPlay: () => context.push(AppRoutes.daily),
      below: daily.streak > 0
          ? _Line(
              icon: JwIcons.flame,
              child: Text(l.homeDailyStreak(daily.streak), style: jw.text.body),
            )
          : DailyCountdown(
              builder: (context, left) => _Line(
                icon: JwIcons.clock,
                child: Flexible(child: Text(l.homeDailyEndsIn(formatCountdown(left)), style: jw.text.body)),
              ),
            ),
    );
  }
}

/// First run: the starter board over the pond.
class _StartHere extends StatelessWidget {
  const _StartHere({required this.info});

  final LayoutInfo info;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return _PondHero(
      tag: l.homeStartHere,
      title: LayoutLabels.layoutName(l, info),
      meta: l.homeFirstBoardMeta(info.tileCount),
      action: l.homePlayFirstBoard,
      onPlay: () => context.push(AppRoutes.game(info.id)),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.child});

  final String icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      JwIcon(icon, size: 20, color: context.jw.textPrimary),
      const SizedBox(width: 10),
      child,
    ],
  );
}

/// The board on offer, the two koi and the button that starts it.
class _PondHero extends ConsumerWidget {
  const _PondHero({
    required this.tag,
    required this.title,
    required this.meta,
    required this.action,
    required this.onPlay,
    this.below,
  });

  final String tag, title, meta, action;
  final VoidCallback onPlay;
  final Widget? below;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jw = context.jw;
    return Column(
      children: [
        Padding(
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
        ConstrainedBox(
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
        SizedBox(height: below == null ? 14 : 19),
        if (below != null) ...[
          Padding(padding: const EdgeInsets.symmetric(horizontal: 22), child: below),
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}
