import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/api/api_result.dart';
import '../../../data/repositories/social_repository.dart';
import '../../../state/data_providers.dart';
import '../../../state/platform_providers.dart';
import '../../../state/social_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/skeleton/jw_skeleton.dart';
import '../../widgets/widgets.dart';
import '../home/layout_labels.dart' show LayoutLabels;
import '../settings/screen_chrome.dart';
import 'leaderboard_widgets.dart';

/// Leaderboard: Today · This week · Friends. The server
/// ranks (stars desc, then time asc); this screen only displays.
class LeaderboardScreen extends ConsumerStatefulWidget {
  const LeaderboardScreen({super.key, this.initialTab = LeaderboardKind.daily});

  final LeaderboardKind initialTab;

  @override
  ConsumerState<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends ConsumerState<LeaderboardScreen> {
  late LeaderboardKind _tab = widget.initialTab;

  /// Which way the last tab change went: 1 forward, -1 back.
  int _way = 1;

  @override
  void initState() {
    super.initState();
    // The tab providers are kept alive; refresh on every visit so a result
    // you just posted (or anyone else's) shows up. The cached page stays
    // visible meanwhile.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshTab();
    });
  }

  /// Loads [_tab] again unless it is loading already.
  void _refreshTab() {
    if (!ref.read(leaderboardProvider(_tab)).isLoading) ref.invalidate(leaderboardProvider(_tab));
    // Whether there are friends at all decides what an empty tab says.
    if (_tab == LeaderboardKind.friends && !ref.read(friendsProvider).isLoading) ref.invalidate(friendsProvider);
  }

  Widget _slide(Widget child, Animation<double> animation) {
    final fade = FadeTransition(opacity: animation, child: child);
    if (JwReduceMotion.of(context)) return fade;
    final entering = child.key == ValueKey(_tab);
    final side = (entering ? 24.0 : -24.0) * _way * (Directionality.of(context) == TextDirection.rtl ? -1 : 1);
    return AnimatedBuilder(
      animation: animation,
      child: fade,
      builder: (_, c) => Transform.translate(offset: Offset(side * (1 - animation.value), 0), child: c),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final haptic = ref.watch(hapticsProvider).selection;
    final view = ref.watch(leaderboardProvider(_tab));
    final daily = ref.watch(dailyProvider).value;
    final catalogue = ref.watch(catalogueProvider).value;
    final layoutId = daily?.layoutId ?? view.value?.page?.layoutId;
    final layoutInfo = layoutId == null ? null : catalogue?.layouts[layoutId];
    final layoutName = layoutInfo == null ? null : LayoutLabels.layoutName(l, layoutInfo);

    return JwPage(
      title: l.leaderboardTitle,
      onHaptic: haptic,
      // The list fades under the tabs itself (below), not under the header.
      scrollFade: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
            child: JwSegmented<LeaderboardKind>(
              segments: {
                LeaderboardKind.daily: l.leaderboardToday,
                LeaderboardKind.weekly: l.leaderboardThisWeek,
                LeaderboardKind.friends: l.leaderboardFriends,
              },
              selected: _tab,
              onHaptic: haptic,
              onChanged: (t) {
                setState(() {
                  _way = t.index > _tab.index ? 1 : -1;
                  _tab = t;
                });
                _refreshTab();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 19, 22, 4),
            // The weekly tab sums the week's dailies, so it isn't
            // "Daily · <layout>".
            child: JwTag(
              _tab == LeaderboardKind.weekly
                  ? l.leaderboardWeeklySubtitle
                  : (layoutName == null ? l.leaderboardDaily : l.leaderboardDailyLayout(layoutName)),
              textAlign: TextAlign.center,
            ),
          ),
          Expanded(
            // Motion: the tab's indicator leads; the new list follows from
            // its side as the old one leaves by the other (220 ms, slowing
            // into place). Reduce motion: a cross-fade.
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: JwReduceMotion.of(context) ? 150 : 220),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: _slide,
              child: KeyedSubtree(
                key: ValueKey(_tab),
                child: _TabBody(kind: _tab, view: view, layoutName: layoutName, onHaptic: haptic),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabBody extends ConsumerWidget {
  const _TabBody({required this.kind, required this.view, required this.layoutName, this.onHaptic});

  final LeaderboardKind kind;
  final AsyncValue<LeaderboardView> view;
  final String? layoutName;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final v = view.value;
    // An empty Friends tab: nobody added yet, or nobody finished today?
    final friends = kind == LeaderboardKind.friends ? ref.watch(friendsProvider) : null;
    final loading = v == null || (friends != null && friends.value == null && friends.isLoading);
    Future<void> refresh() async {
      await ref.read(leaderboardProvider(kind).notifier).refresh();
      if (!context.mounted) return;
      final failure = ref.read(leaderboardProvider(kind)).value?.failure;
      if (failure == null) return;
      final offline = failure == ApiFailure.offlineOrTransport || failure == ApiFailure.timeout;
      showJwToast(context, offline ? l.commonOffline : l.authErrorUnknown, icon: JwIcons.info);
    }

    return JwSkeletonSwitcher(
      loading: loading,
      skeleton: const JwSkeletonPage(heights: [200, 220, 57]),
      builder: (context) {
        final page = v!.page;
        final others = page?.entries.where((e) => !e.isMe).length ?? 0;
        final list = friends?.value;

        // Friends tab with nobody to compare against. Friends who haven't
        // finished today's board are not "no friends".
        if (list != null && list.loaded && list.friends.isEmpty && (page != null || v.isUnavailable) && others == 0) {
          return JwMomentPage(
            child: JwMoment(
              title: l.leaderboardNoFriendsTitle,
              body: l.leaderboardNoFriendsBody,
              actionLabel: l.leaderboardAddFriends,
              onHaptic: onHaptic,
              onAction: () => context.push(AppRoutes.friends),
            ),
          );
        }

        if (page == null || page.isEmpty) {
          // Never claim "no times yet" for a board that didn't load.
          if (v.failure != null && !v.isUnavailable) {
            final offline =
                v.failure == ApiFailure.offlineOrTransport ||
                v.failure == ApiFailure.timeout ||
                v.failure == ApiFailure.serverUnavailable;
            return JwMomentPage(
              child: JwMoment(
                title: offline ? l.commonOfflineTitle : l.leaderboardTitle,
                body: offline ? l.leaderboardOfflineBody : l.authErrorUnknown,
                actionLabel: l.commonRetry,
                busy: view.isLoading,
                onHaptic: onHaptic,
                onAction: () => unawaited(refresh()),
              ),
            );
          }
          final weekly = kind == LeaderboardKind.weekly;
          return JwMomentPage(
            child: JwMoment(
              title: weekly ? l.leaderboardEmptyWeekTitle : l.leaderboardEmptyTitle,
              body: layoutName == null ? l.leaderboardEmptyBodyGeneric : l.leaderboardEmptyBody(layoutName!),
              actionLabel: l.leaderboardPlayToday,
              onHaptic: onHaptic,
              onAction: () => context.push(AppRoutes.dailyPlay),
            ),
          );
        }

        final top = page.entries.take(3).toList();
        final rest = page.entries.skip(3).toList();
        final me = page.me;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              // Fades under the tabs, and above the pinned "You" row.
              child: JwScrollFade(
                top: 22,
                bottom: me == null ? 0 : 28,
                child: RefreshIndicator(
                  color: context.jw.accent,
                  backgroundColor: context.jw.sheet,
                  onRefresh: refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      22,
                      14,
                      22,
                      me == null ? 24 + MediaQuery.paddingOf(context).bottom : 16,
                    ),
                    children: [
                      JwFadeUp(child: Podium(entries: top)),
                      if (rest.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        JwFadeUp(
                          index: 1,
                          child: JwListGroup(children: [for (final e in rest) LeaderboardRow(entry: e)]),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (me != null)
              Padding(
                padding: EdgeInsets.fromLTRB(22, 4, 22, 16 + MediaQuery.paddingOf(context).bottom),
                child: YouRow(me: me, caption: _youCaption(l, me, page)),
              ),
          ],
        );
      },
    );
  }

  String _youCaption(AppLocalizations l, LeaderboardMe me, LeaderboardPage page) {
    final pct = me.topPercent;
    return switch (kind) {
      LeaderboardKind.friends => l.leaderboardYouFriends(me.entry.rank, page.entries.length),
      LeaderboardKind.weekly => pct == null ? l.leaderboardYouRank(me.entry.rank) : l.leaderboardYouTopWeek(pct),
      LeaderboardKind.daily => pct == null ? l.leaderboardYouRank(me.entry.rank) : l.leaderboardYouTopToday(pct),
    };
  }
}
