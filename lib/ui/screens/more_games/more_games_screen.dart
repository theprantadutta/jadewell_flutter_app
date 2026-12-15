import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/cross_promo.dart';
import '../../../platform/analytics/analytics_service.dart';
import '../../../state/cross_promo_providers.dart';
import '../../../state/platform_providers.dart';
import '../../components/components.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/clay.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/widgets.dart';
import '../settings/screen_chrome.dart';

/// More games: the owner's other games, one card each, opened only from
/// Settings → More games (docs/CROSS_PROMO.md). Only games live on this
/// platform's store are listed ([promotedGamesProvider]).
///
/// Store-policy rules live on [PromotedGame]: no reward for installing,
/// opened only by the player's tap, each platform links to its own store.
///
/// Analytics: `more_games` with `stage` `opened` (+ `source`) once per
/// visit, `shown` per card once per visit (when the list first builds it),
/// `tapped` and `open_failed` (+ `game`).
class MoreGamesScreen extends ConsumerStatefulWidget {
  const MoreGamesScreen({super.key, this.source = 'direct'});

  /// Entry point for `more_games` `opened`: `settings`, or `direct`.
  final String source;

  @override
  ConsumerState<MoreGamesScreen> createState() => _MoreGamesScreenState();
}

class _MoreGamesScreenState extends ConsumerState<MoreGamesScreen> {
  late final AnalyticsService _analytics;

  /// Cards already logged as `shown` on this visit (a lazy list rebuilds a
  /// card scrolled back into view).
  final _shown = <String>{};

  @override
  void initState() {
    super.initState();
    _analytics = ref.read(analyticsProvider);
    _log('opened', {'source': widget.source});
  }

  void _log(String stage, [Map<String, Object> params = const {}]) =>
      unawaited(_analytics.log(AnalyticsEvents.moreGames, {'stage': stage, ...params}));

  void _onShown(PromotedGame game) {
    if (_shown.add(game.id)) _log('shown', {'game': game.id});
  }

  Future<void> _open(PromotedGame game, Uri url) async {
    _log('tapped', {'game': game.id});
    final opened = await ref.read(externalUrlOpenerProvider)(url);
    if (opened) return;
    _log('open_failed', {'game': game.id});
    if (mounted) showJwToast(context, AppLocalizations.of(context).moreGamesOpenFailed);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final platform = ref.watch(storePlatformProvider);
    final games = ref.watch(promotedGamesProvider);
    final haptic = ref.watch(hapticsProvider).selection;
    return JwPage(
      title: l.moreGamesTitle,
      subtitle: l.moreGamesSubtitle,
      onHaptic: haptic,
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(16, 18, 16, 24 + MediaQuery.paddingOf(context).bottom),
        itemCount: games.length,
        itemBuilder: (context, i) {
          final game = games[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: MoreGameCard(
              key: ValueKey('more-games-${game.id}'),
              game: game,
              description: moreGameDescription(l, game.id),
              onShown: () => _onShown(game),
              onHaptic: haptic,
              onOpen: () => _open(game, game.urlFor(platform)!),
            ),
          );
        },
      ),
    );
  }
}

/// The translated one-liner for a promoted game, or null if it has none.
String? moreGameDescription(AppLocalizations l, String id) => switch (id) {
      'snake_classic' => l.moreGamesSnakeClassic,
      'cosmo_strike' => l.moreGamesCosmoStrike,
      'sunstone' => l.moreGamesSunstone,
      'pourfect' => l.moreGamesPourfect,
      'screw_out' => l.moreGamesScrewOut,
      'gridwell' => l.moreGamesGridwell,
      'featherwell' => l.moreGamesFeatherwell,
      _ => null,
    };

/// One game: its icon, name and line, and a Get button. The whole card
/// opens the store page too.
class MoreGameCard extends StatefulWidget {
  const MoreGameCard({
    super.key,
    required this.game,
    required this.description,
    required this.onShown,
    required this.onOpen,
    this.onHaptic,
  });

  final PromotedGame game;
  final String? description;

  /// Called once when the card is first built (the `shown` count).
  final VoidCallback onShown;
  final VoidCallback onOpen;
  final VoidCallback? onHaptic;

  @override
  State<MoreGameCard> createState() => _MoreGameCardState();
}

class _MoreGameCardState extends State<MoreGameCard> {
  @override
  void initState() {
    super.initState();
    widget.onShown();
  }

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    const icon = 60.0;
    final description = widget.description;
    return ClayPressable(
      decoration: jw.clay(ClayLevel.raised, radius: 24),
      onTap: widget.onOpen,
      onHaptic: widget.onHaptic,
      semanticLabel: l.moreGamesCardSemantics(widget.game.name, description ?? ''),
      pressedScale: 0.985,
      padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 14, 14),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(icon * 0.23),
            child: Image.asset(
              widget.game.iconAsset,
              width: icon,
              height: icon,
              filterQuality: FilterQuality.medium,
              // A missing asset must never break the screen.
              errorBuilder: (_, _, _) => const SizedBox.square(dimension: icon),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // The store name, never translated.
                Text(
                  widget.game.name,
                  style: jw.text.h3.copyWith(fontSize: 18, height: 1.2),
                ),
                if (description != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    description,
                    style: jw.text.callout.copyWith(fontSize: 14.5, fontWeight: FontWeight.w400, color: jw.textMuted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          PrimaryButton(
            label: l.moreGamesGet,
            height: 40,
            fill: JwFill.mint,
            onHaptic: widget.onHaptic,
            onPressed: widget.onOpen,
          ),
        ],
      ),
    );
  }
}
