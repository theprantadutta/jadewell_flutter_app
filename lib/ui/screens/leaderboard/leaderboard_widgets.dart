import 'package:flutter/widgets.dart';

import '../../../data/repositories/social_repository.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/widgets.dart';
import '../home/layout_labels.dart' show formatClock;

/// Up to three stars drawn, or a count for weekly totals ("★ 14").
class _Stars extends StatelessWidget {
  const _Stars({required this.stars, this.ink});

  final int stars;

  /// On a podium column: its own ink.
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final color = ink ?? jw.star;
    if (stars <= 3 && ink == null) return StarRow(earned: stars);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (stars <= 3)
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: CustomPaint(
                size: const Size.square(12),
                painter: JwStarPainter(color.withValues(alpha: i < stars ? 0.85 : 0.2)),
              ),
            )
        else ...[
          CustomPaint(size: const Size.square(13), painter: JwStarPainter(color)),
          const SizedBox(width: 4),
          Text('$stars', style: jw.text.numM.copyWith(fontSize: 14, color: ink)),
        ],
      ],
    );
  }
}

String _entryLabel(AppLocalizations l, LeaderboardEntry e) =>
    l.leaderboardEntrySemantics(e.rank, e.displayName, e.stars, formatClock(e.timeMs));

/// Top three: initials over coloured columns, 1st in the middle and tallest.
///
/// Motion: third place rises out of the baseline first, then second, then
/// first (80 ms apart, 360 ms each, slowing into place); each name fades in
/// as its column arrives, so the winner is last. Reduce motion: no rise.
class Podium extends StatelessWidget {
  const Podium({super.key, required this.entries});

  /// Up to three, in rank order.
  final List<LeaderboardEntry> entries;

  @override
  Widget build(BuildContext context) {
    LeaderboardEntry? at(int i) => entries.length > i ? entries[i] : null;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: _PodiumSlot(entry: at(1), height: 105)),
            const SizedBox(width: 10),
            Expanded(child: _PodiumSlot(entry: at(0), height: 126)),
            const SizedBox(width: 10),
            Expanded(child: _PodiumSlot(entry: at(2), height: 92)),
          ],
        ),
      ),
    );
  }
}

class _PodiumSlot extends StatelessWidget {
  const _PodiumSlot({required this.entry, required this.height});

  final LeaderboardEntry? entry;
  final double height;

  static const _shape = BorderRadius.vertical(top: Radius.circular(25), bottom: Radius.circular(8));

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final e = entry;
    if (e == null) {
      return DecoratedBox(
        decoration: BoxDecoration(color: jw.disc, borderRadius: _shape),
        child: SizedBox(height: height),
      );
    }
    final fill = JwFill.forRank(e.rank);
    final ink = jw.onFill(fill);
    final reduce = JwReduceMotion.of(context);
    final delay = 80 * (3 - e.rank.clamp(1, 3));
    Widget rise(Widget Function(double t, Widget child) build, Widget child) => TweenAnimationBuilder<double>(
      tween: Tween(begin: reduce ? 1 : 0, end: 1),
      duration: Duration(milliseconds: delay + 360),
      curve: Interval(delay / (delay + 360), 1, curve: Curves.easeOutCubic),
      builder: (_, t, child) => build(t, child!),
      child: child,
    );
    return Semantics(
      label: _entryLabel(l, e),
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          rise(
            (t, child) => Opacity(opacity: ((t - 0.4) / 0.6).clamp(0.0, 1.0), child: child),
            Column(
              children: [
                JwAvatar(name: e.displayName, fill: fill),
                const SizedBox(height: 7),
                Text(
                  e.isMe ? l.leaderboardYou : e.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: jw.text.body.copyWith(fontSize: 15),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          rise(
            (t, child) => ClipRect(
              clipBehavior: t == 1 ? Clip.none : Clip.hardEdge,
              child: FractionalTranslation(translation: Offset(0, 1 - t), child: child),
            ),
            DecoratedBox(
              decoration: BoxDecoration(color: jw.fillColor(fill), borderRadius: _shape),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: height, minWidth: double.infinity),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 13, 6, 10),
                  child: Column(
                    children: [
                      Text('${e.rank}', style: jw.text.h1.copyWith(fontSize: 38, height: 1.1, color: ink)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(formatClock(e.timeMs), style: jw.text.numM.copyWith(fontSize: 15, color: ink)),
                      ),
                      const SizedBox(height: 3),
                      _Stars(stars: e.stars, ink: ink),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rank, player, stars and time.
class LeaderboardRow extends StatelessWidget {
  const LeaderboardRow({super.key, required this.entry, this.caption});

  final LeaderboardEntry entry;

  /// A line under the name ("Top 18% today").
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final e = entry;
    final row = JwListRow(
      leading: JwDisc(
        fill: e.isMe && caption == null ? JwFill.jade : null,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('${e.rank}', textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 16)),
          ),
        ),
      ),
      title: e.isMe ? l.leaderboardYou : e.displayName,
      subtitle: caption,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Stars(stars: e.stars),
          const SizedBox(width: 12),
          Text(formatClock(e.timeMs), style: jw.text.numM),
        ],
      ),
    );
    return Semantics(
      label: caption == null ? _entryLabel(l, e) : '${_entryLabel(l, e)}. $caption',
      excludeSemantics: true,
      child: row,
    );
  }
}

/// The pinned "You · Top 18% today" row.
class YouRow extends StatelessWidget {
  const YouRow({super.key, required this.me, required this.caption});

  final LeaderboardMe me;
  final String caption;

  @override
  Widget build(BuildContext context) => JwListGroup(
    children: [LeaderboardRow(entry: me.entry, caption: caption)],
  );
}
