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
import '../../theme/jw_tokens.dart';
import '../../widgets/fit_middle.dart';
import '../../widgets/skeleton/jw_skeleton.dart' show JwFadeUp;
import '../../widgets/widgets.dart';
import '../settings/screen_chrome.dart';
import 'shooter_scene.dart';

/// More games: Space Shooter Classic on top, playing by itself, and the
/// owner's other games under it, all in view at once. Opened only from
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
    void open(PromotedGame game) => unawaited(_open(game, game.urlFor(platform)!));
    final featured = games.where((g) => g.id == CrossPromo.featuredId).firstOrNull;
    final others = [
      for (final g in games)
        if (g != featured) g,
    ];
    final wide = JwTabletScale.isTablet(context);

    return JwPage(
      title: l.moreGamesTitle,
      onHaptic: haptic,
      child: LayoutBuilder(
        builder: (context, box) {
          final padding = EdgeInsets.fromLTRB(22, 16, 22, 16 + MediaQuery.paddingOf(context).bottom);
          final width = box.maxWidth - padding.horizontal;
          return SingleChildScrollView(
            padding: padding,
            child: FitMiddle(
              // The live picture gives way, so all the games show at once.
              height: box.maxHeight - padding.vertical,
              minMiddle: featured == null ? 0 : 118,
              top: const SizedBox.shrink(),
              middle: featured == null
                  ? const SizedBox.shrink()
                  : ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: width * (wide ? 0.62 : 0.72)),
                      child: _FeaturedPicture(onOpen: () => open(featured), onHaptic: haptic),
                    ),
              bottom: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (featured != null)
                    JwFadeUp(
                      child: FeaturedGame(
                        key: ValueKey('more-games-${featured.id}'),
                        game: featured,
                        description: moreGameDescription(l, featured.id) ?? '',
                        onShown: () => _onShown(featured),
                        onHaptic: haptic,
                        onOpen: () => open(featured),
                      ),
                    ),
                  if (others.isNotEmpty) ...[
                    JwSectionTitle(l.moreGamesOthers, top: 18, bottom: 8),
                    JwFadeUp(
                      index: 1,
                      child: JwPanel(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                        child: LayoutBuilder(
                          builder: (context, panel) => Wrap(
                            alignment: WrapAlignment.center,
                            children: [
                              for (final game in others)
                                SizedBox(
                                  width: (panel.maxWidth / 3).floorToDouble(),
                                  child: MoreGameTile(
                                    key: ValueKey('more-games-${game.id}'),
                                    game: game,
                                    description: moreGameDescription(l, game.id),
                                    onShown: () => _onShown(game),
                                    onHaptic: haptic,
                                    onOpen: () => open(game),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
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

const _pictureRadius = Radius.circular(JwRadius.xl);

/// The featured game playing on its own green screen; a tap opens the store.
class _FeaturedPicture extends StatelessWidget {
  const _FeaturedPicture({required this.onOpen, required this.onHaptic});

  final VoidCallback onOpen, onHaptic;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: double.infinity,
    child: ExcludeSemantics(
      child: GestureDetector(
        onTap: () {
          onHaptic();
          onOpen();
        },
        child: const ClipRRect(
          borderRadius: BorderRadius.vertical(top: _pictureRadius),
          child: ShooterScene(),
        ),
      ),
    ),
  );
}

/// Under the picture: the featured game's icon, name, line and big button.
class FeaturedGame extends StatefulWidget {
  const FeaturedGame({
    super.key,
    required this.game,
    required this.description,
    required this.onShown,
    required this.onOpen,
    required this.onHaptic,
  });

  final PromotedGame game;
  final String description;
  final VoidCallback onShown, onOpen, onHaptic;

  @override
  State<FeaturedGame> createState() => _FeaturedGameState();
}

class _FeaturedGameState extends State<FeaturedGame> {
  @override
  void initState() {
    super.initState();
    widget.onShown();
  }

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: jw.panel,
        border: Border.all(color: jw.panelBorder),
        borderRadius: const BorderRadius.vertical(bottom: _pictureRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _GameIcon(game: widget.game, size: 60),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The store name, never translated.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(widget.game.name, maxLines: 1, style: jw.text.h3),
                      ),
                      const SizedBox(height: 2),
                      Text(widget.description, style: jw.text.callout.copyWith(color: jw.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            JwButton.primary(
              label: l.moreGamesGetFree,
              icon: JwIcons.download,
              expand: true,
              semanticLabel: '${l.moreGamesGetFree}, ${widget.game.name}',
              onHaptic: widget.onHaptic,
              onPressed: widget.onOpen,
            ),
          ],
        ),
      ),
    );
  }
}

class _GameIcon extends StatelessWidget {
  const _GameIcon({required this.game, required this.size});

  final PromotedGame game;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.26),
    child: Image.asset(
      game.iconAsset,
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      // A missing asset must never break the screen.
      errorBuilder: (_, _, _) => SizedBox.square(dimension: size),
    ),
  );
}

/// Another game: its icon, name and Get. The whole tile opens its store page.
class MoreGameTile extends StatefulWidget {
  const MoreGameTile({
    super.key,
    required this.game,
    required this.description,
    required this.onShown,
    required this.onOpen,
    required this.onHaptic,
  });

  final PromotedGame game;

  /// Read out by screen readers; the tile has no room for it.
  final String? description;

  /// Called once when the tile is first built (the `shown` count).
  final VoidCallback onShown;
  final VoidCallback onOpen, onHaptic;

  @override
  State<MoreGameTile> createState() => _MoreGameTileState();
}

class _MoreGameTileState extends State<MoreGameTile> {
  @override
  void initState() {
    super.initState();
    widget.onShown();
  }

  void _tap() {
    widget.onHaptic();
    widget.onOpen();
  }

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    return Semantics(
      button: true,
      label: l.moreGamesCardSemantics(widget.game.name, widget.description ?? ''),
      excludeSemantics: true,
      onTap: _tap,
      child: JwPressFade(
        onTap: _tap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Column(
            children: [
              _GameIcon(game: widget.game, size: JwTabletScale.isTablet(context) ? 76 : 60),
              const SizedBox(height: 7),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(widget.game.name, maxLines: 1, style: jw.text.callout.copyWith(color: jw.textPrimary)),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(l.moreGamesGet, maxLines: 1, style: jw.text.title.copyWith(color: jw.accent)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
