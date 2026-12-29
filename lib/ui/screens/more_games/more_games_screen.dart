import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/cross_promo.dart';
import '../../../platform/analytics/analytics_service.dart';
import '../../../state/cross_promo_providers.dart';
import '../../../state/platform_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/jw_tablet_scale.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/widgets.dart';
import '../settings/screen_chrome.dart';

/// More games: the owner's other games, one row each, opened only from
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

  /// Games already logged as `shown` on this visit.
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
      onHaptic: haptic,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(22, 0, 22, 24 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JwSectionTitle(l.moreGamesSubtitle, top: 18),
            JwListGroup(
              children: [
                for (final game in games)
                  MoreGameRow(
                    key: ValueKey('more-games-${game.id}'),
                    game: game,
                    description: moreGameDescription(l, game.id),
                    onShown: () => _onShown(game),
                    onHaptic: haptic,
                    onOpen: () => _open(game, game.urlFor(platform)!),
                  ),
              ],
            ),
          ],
        ),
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

/// One game: its icon, name and line, and Get. The row opens its store page.
class MoreGameRow extends StatefulWidget {
  const MoreGameRow({
    super.key,
    required this.game,
    required this.description,
    required this.onShown,
    required this.onOpen,
    this.onHaptic,
  });

  final PromotedGame game;
  final String? description;

  /// Called once when the row is first built (the `shown` count).
  final VoidCallback onShown;
  final VoidCallback onOpen;
  final VoidCallback? onHaptic;

  @override
  State<MoreGameRow> createState() => _MoreGameRowState();
}

class _MoreGameRowState extends State<MoreGameRow> {
  @override
  void initState() {
    super.initState();
    widget.onShown();
  }

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final icon = JwTabletScale.isTablet(context) ? 72.0 : 53.0;
    return JwListRow(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(icon * 0.28),
        child: Image.asset(
          widget.game.iconAsset,
          width: icon,
          height: icon,
          filterQuality: FilterQuality.medium,
          // A missing asset must never break the screen.
          errorBuilder: (_, _, _) => SizedBox.square(dimension: icon),
        ),
      ),
      // The store name, never translated.
      title: widget.game.name,
      subtitle: widget.description,
      trailing: Text(l.moreGamesGet, style: jw.text.title.copyWith(color: jw.accent)),
      semanticLabel: l.moreGamesCardSemantics(widget.game.name, widget.description ?? ''),
      onHaptic: widget.onHaptic,
      onTap: widget.onOpen,
    );
  }
}
