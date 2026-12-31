import 'package:flutter/foundation.dart' show TargetPlatform;

/// Another game by the same developer, shown on Settings → More games
/// (docs/CROSS_PROMO.md).
///
/// Store-policy rules (they must hold; re-check before adding anything):
/// * No reward of any kind for installing or opening a promoted game
///   (Google Play's incentivized-install ban, App Store guideline 3.2.2).
/// * A plain list, opened only by the player's own tap: never a pop-up,
///   never at launch, during play or on the cleared screen.
/// * Each platform links to its own store only: a Play link never shows on
///   iOS and an App Store link never on Android. A game without a listing on
///   this platform's store is hidden; web and desktop show nothing.
/// * Only the owner's own games, with the live listing's name and icon.
/// * Jadewell is not in Designed for Families or the Kids category; if it
///   ever is, store links need a parental gate first.
class PromotedGame {
  const PromotedGame({
    required this.id,
    required this.name,
    required this.iconAsset,
    this.playId,
    this.appStoreId,
  });

  /// Analytics id (`game` param of `more_games`).
  final String id;

  /// The store listing's short name. Never translated.
  final String name;

  /// 192 px icon in `assets/cross_promo/`, from the game's own app icon.
  final String iconAsset;

  /// Google Play package name; null while the game is not live on Play.
  final String? playId;

  /// Numeric App Store id; null while the game is not live on the App Store.
  final String? appStoreId;

  /// The store link for [platform], or null when this game has no listing
  /// on that platform's store (or [platform] is null: web, desktop).
  ///
  /// Play carries a referrer (Play Console → acquisition by `utm_source`);
  /// the App Store link a campaign token `ct` (App Store Connect → App
  /// Analytics → Campaigns).
  Uri? urlFor(TargetPlatform? platform) => switch (platform) {
        TargetPlatform.android when playId != null => Uri.parse(
            'https://play.google.com/store/apps/details?id=$playId'
            '&referrer=utm_source%3Djadewell%26utm_medium%3Dmore_games',
          ),
        TargetPlatform.iOS when appStoreId != null =>
          Uri.parse('https://apps.apple.com/app/id$appStoreId?ct=jadewell_more_games&mt=8'),
        _ => null,
      };
}

abstract final class CrossPromo {
  /// Space Shooter Classic, under its analytics id from before the rename.
  static const featuredId = 'cosmo_strike';

  /// The owner's other GAMES (not the productivity apps), in display order.
  /// Ids checked 2026-12-15 (docs/CROSS_PROMO.md says where). Featherwell is
  /// App Store only while its Android version is in closed testing.
  /// The first one gets the big spot at the top ([featuredId]).
  static const List<PromotedGame> games = [
    // Cosmo Strike until its 4.0.0 (Dec 2026); its ids kept the old name.
    PromotedGame(
      id: featuredId,
      name: 'Space Shooter Classic',
      iconAsset: 'assets/cross_promo/cosmo_strike.png',
      playId: 'com.pranta.cosmostrike',
      appStoreId: '6824382793',
    ),
    PromotedGame(
      id: 'snake_classic',
      name: 'Snake Classic',
      iconAsset: 'assets/cross_promo/snake_classic.png',
      playId: 'com.pranta.snakeclassic',
      appStoreId: '6779621362',
    ),
    PromotedGame(
      id: 'sunstone',
      name: 'Sunstone',
      iconAsset: 'assets/cross_promo/sunstone.png',
      playId: 'com.pranta.sunstone',
      appStoreId: '6818707768',
    ),
    PromotedGame(
      id: 'pourfect',
      name: 'Pourfect',
      iconAsset: 'assets/cross_promo/pourfect.png',
      playId: 'com.pranta.pourfect',
      appStoreId: '6824137375',
    ),
    PromotedGame(
      id: 'screw_out',
      name: 'Screw Out',
      iconAsset: 'assets/cross_promo/screw_out.png',
      playId: 'com.pranta.screwout',
      appStoreId: '6825659147',
    ),
    PromotedGame(
      id: 'gridwell',
      name: 'Gridwell',
      iconAsset: 'assets/cross_promo/gridwell.png',
      playId: 'com.pranta.gridwell',
      appStoreId: '6834377123',
    ),
    PromotedGame(
      id: 'featherwell',
      name: 'Featherwell',
      iconAsset: 'assets/cross_promo/featherwell.png',
      appStoreId: '6844372274',
    ),
  ];

  /// The games with a store link on [platform] (none on web / desktop).
  static List<PromotedGame> forPlatform(TargetPlatform? platform) => [
        for (final g in games)
          if (g.urlFor(platform) != null) g,
      ];
}
