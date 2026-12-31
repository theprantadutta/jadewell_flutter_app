# More games (cross-promotion)

Settings → Support → **More games** (also Meet the developer → More games).
**Space Shooter Classic** (Cosmo Strike until Dec 2026; same store ids, same
analytics id `cosmo_strike`) has the big spot: a live picture of the game drawn
from its own pixels (`shooter_scene.dart`), its line and "Get it free". The
other games follow as icon tiles. It all fits one screen without scrolling. Same pattern as Snake Classic's MORE GAMES screen
(snake-classic repo, `CLAUDE.md` "More games cross-promotion (8.1)").

- Catalogue: `CrossPromo.games` in `lib/data/models/cross_promo.dart`.
- Platform filter, link opener: `lib/state/cross_promo_providers.dart`
  (`storePlatformProvider`, `promotedGamesProvider`, `externalUrlOpenerProvider`).
- Screen: `lib/ui/screens/more_games/more_games_screen.dart`, route
  `/more-games` (`AppRoutes.moreGamesFrom('settings')`), route name `more_games`.
- Settings row: `settings_screen.dart`, Support group, after Share Jadewell.
- Icons: `assets/cross_promo/*.png`, 192 px.
- Tests: `test/screens/more_games/more_games_screen_test.dart`, plus the
  Settings row tests in `test/screens/settings/settings_screen_test.dart`.

**Home has no entry.** Home's header has only the Statistics and Settings icon
buttons, no menu or overflow where a "More games" item could sit quietly, so
Settings is the only entry point.

## The list (checked 2026-12-15)

The owner's other **games** only, not the productivity apps. Jadewell itself is
never listed. A game shows only on the store where it is live.

| Game | Google Play | App Store | Where the id was confirmed |
|---|---|---|---|
| Snake Classic | `com.pranta.snakeclassic` | `6779621362` | snake-classic `android/app/build.gradle*` applicationId; App Store id in its `README.md` and backend `wwwroot/marketing.html` |
| Space Shooter Classic (was Cosmo Strike) | `com.pranta.cosmostrike` | `6824382793` | Snake's `cross_promo.dart`; cosmo-strike docs; AdMob app list |
| Sunstone | `com.pranta.sunstone` | `6818707768` | Snake's list; Sunstone docs (App Store Connect app id) |
| Pourfect | `com.pranta.pourfect` | `6824137375` | Snake's list; Pourfect docs; AdMob app list |
| Screw Out | `com.pranta.screwout` | `6825659147` | Snake's list (Play); App Store from the AdMob app list (live as "Screw Out: Blueprint Puzzle"), same id as screw-out `docs/MACOS_NOTES.md` |
| Gridwell | `com.pranta.gridwell` | `6834377123` | Snake's list; Gridwell backend `marketing.html`; AdMob app list |
| Featherwell | (closed testing: not shown) | `6844372274` | AdMob app list (live as "Featherwell: Bird Sort Puzzle"); Featherwell `docs/app-store.md` |

So Android shows 6 games and iOS shows 7 (Featherwell last). Web and desktop
show none, and the Settings row is hidden there.

## Store-policy rules (must hold)

- **No reward** of any kind for installing or opening a promoted game (Google
  Play's incentivized-install ban, App Store guideline 3.2.2). No coins, hints,
  unlocks or "thank you" bonuses.
- **Player-initiated only:** a normal list opened by the player's tap in
  Settings. Never a pop-up or interstitial, never at launch, during play, or on
  the cleared screen.
- **Platform-correct links:** Android links only to Google Play, iOS only to
  the App Store (`PromotedGame.urlFor`). A game without a listing on this
  platform's store is hidden; web and desktop show nothing.
- **Only the owner's own games**, with the live listing's name and icon. The
  card shows the short brand name (as Snake does); the icon comes from the
  game's own iOS 1024 app icon.
- **Not a kids app.** Jadewell is rated App Store 4+ (Games › Puzzle + Board,
  not the Kids category), its privacy policy says it is "not directed at
  children under 13", and ads run with child-directed treatment unspecified
  (`docs/ADS.md`). Nothing in the repo puts it in Google Play's Designed for
  Families programme. If Jadewell ever targets children (Families / Kids
  category), the store links need a parental gate first.

## Attribution

- **Google Play:** `https://play.google.com/store/apps/details?id=<pkg>&referrer=utm_source%3Djadewell%26utm_medium%3Dmore_games`
  (the referrer is URL-encoded, as Snake does). Installs show in each game's
  Play Console → Statistics / acquisition reports by `utm_source = jadewell`.
- **App Store:** `https://apps.apple.com/app/id<id>?ct=jadewell_more_games&mt=8`.
  Shows in each game's App Store Connect → App Analytics → Campaigns.
- In Jadewell's GA4: `more_games` (docs/ANALYTICS.md). Tap rate per game =
  `tapped` ÷ `shown`.

Links open with `url_launcher` in `LaunchMode.externalApplication` (the Play
Store or App Store app). If nothing opens, `open_failed` is logged and a toast
says "Couldn't open the store."

## Adding or changing a game

Ask the owner first. Then:

1. Confirm the live store id(s) (AdMob app list or the game's own repo docs).
   Never guess an id; leave a store out until it is confirmed live there.
2. Add a `PromotedGame` to `CrossPromo.games` (analytics `id` in snake_case,
   the listing's short `name`, `playId` and/or `appStoreId`).
3. Add a 192 px icon to `assets/cross_promo/`, resized from the game's iOS
   1024 AppIcon (Python PIL, LANCZOS, `optimize=True`).
4. Add a `moreGames<Name>` one-liner to every arb in `lib/ui/l10n/` (15) and a
   case in `moreGameDescription`.
5. Update the table above and the expectations in the More games tests.

When a listed game launches on its other store (Featherwell on Google Play),
add the missing id; the card then appears there by itself.
