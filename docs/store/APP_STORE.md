# App Store (iOS) setup

Set up 2026-11-21.

## Store names

- **App Store:** from 2.0.0 `Mahjong Solitaire: Jadewell`, the same as Google Play; Apple accepted it in this word order.
  Before that `Jadewell: Mahjong Tiles` (`Jadewell: Mahjong Solitaire` is taken by another developer). Russian, Arabic,
  Japanese and Korean lead with the local word: `app_store_listing.json`.
- **Google Play:** `Mahjong Solitaire: Jadewell`, short description `Mahjong solitaire tile matching: clear relaxing
  boards and a daily puzzle` (sent for review 2026-11-25). The names differ on purpose: almost all of Snake Classic's
  installs come from Play search on its lead keyword, so the Play title leads with "Mahjong Solitaire". Avoid
  "new", "free", "best" or prices in the short description: Play flags them as store-status/promotion keywords
  and may stop promoting the app.

## Identifiers

| | |
|---|---|
| App Store name | Jadewell: Mahjong Tiles |
| Apple ID (App Store Connect) | 6837629101 |
| Bundle ID | `com.pranta.jadewell` (explicit; In-App Purchase, Push Notifications, Sign in with Apple) |
| SKU | `jadewell-ios` |
| Primary language | English (U.S.) |
| Team | 9M6X7M798T |

## App Store Connect listing (set up 2026-11-21)

**Submitted for review 2026-11-21:** version 1.0.6 (build 8) together with the Remove ads in-app purchase.
Build 8 makes Apple token revocation best effort on account deletion, so no Services ID or private key is
needed in Firebase for deletion to work.

- Subtitle: `Mahjong Solitaire Tile Match`. Category: Games › Puzzle + Board, secondary Entertainment.
- Age rating 4+ (only "Advertising: yes"). Content rights: no third-party content.
- Free; available in 174 regions (all except China mainland, which needs an ICP filing and security assessment).
- Privacy Policy URL: https://legal.pranta.dev/jadewell/privacy. App Privacy labels published: linked to the user are
  email, user ID, gameplay content and purchase history (app functionality); used for tracking are device ID,
  advertising data and coarse location (AdMob, after ATT); not linked are product interaction, crash, performance
  and other diagnostic data.
- Support URL https://jadewell.pranta.dev/support, Marketing URL https://jadewell.pranta.dev/marketing
  (served by jadewell-dotnet-api `wwwroot`, commit 5d85694; live once deployed).
- Version 1.0.6: description, keywords, promo text, copyright "2026 Pranta Dutta", review contact and notes,
  sign-in not required. Screenshots: 8 × iPhone 6.3" (1206×2622) and 8 × iPad 13" (2064×2752) from
  `app-store-screenshots/marketing/`.
- In-app purchase "Remove ads": `com.pranta.jadewell.remove_ads`, non-consumable, Apple ID 6837640005.
  Shipped with 1.0.6 at $1.99; lowered to $0.99 on 2026-12-16 (all regions, effective immediately).

1.0.6 was approved and is live.

## Version 1.1.0 (build 11, live since 2026-12-16)

- New in-app purchases, both non-consumable, all 175 regions, review screenshot of the purchase screen:
  - "Jadewell Plus": `com.pranta.jadewell.plus`, $2.99, Apple ID 6847768077.
  - "Jadewell Plus 3-day Trial": `com.pranta.jadewell.plus_trial`, $0.00, Apple ID 6847769650. A free
    product that starts the one-time, non-renewing trial (guideline 3.1.1; see `docs/IAP.md`).
  Both go to review with the 1.1.0 submission.
- Listing localized into Arabic, Portuguese (Brazil), Spanish (Mexico), Spanish (Spain) and Turkish:
  name and subtitle on App Information; description, keywords, promo text and What's New on the version.
  Texts reuse `docs/STORE_LISTING_TRANSLATIONS.md`; screenshots fall back to English.
  Names: pt "Jadewell: Paciência Mahjong", es "Jadewell: Mahjong Solitario", ar "Jadewell: ماهجونغ سوليتير",
  tr "Jadewell: Mahjong Solitaire".
- Review notes extended with the two new products and where to find them (Settings › Remove ads & Plus).
- The backend must serve `POST /api/v1/purchases/trial` before release (migration PlusTrial already applied).

## Version 2.0.0 (build 12, sent for review 2026-12-29, live since)

- 16 listings, all filled in: English (U.S.), Spanish (Mexico and Spain), Portuguese (Brazil), German, French, Italian,
  Indonesian, Polish, Turkish, Russian, Arabic, Hindi, Bangla, Japanese, Korean. Each has its own name, subtitle,
  keywords, texts, privacy policy URL and 8 iPhone and 8 iPad pictures.
- Keywords come from Apple's own search suggestions per country (2026-12-29). Words people search that we leave out:
  "no ads" in any language (untrue), and other games' names.
- App Compliance, China mainland: security assessment "No" (no messaging) and AI content "No" (the game has none).
- Age rating answers unchanged, 4+. "Contests" is still "None"; Apple's text mentions competing for rankings, and
  Jadewell has leaderboards. "Infrequent" also gives 4+, "Frequent" 13+.
- App Store Connect tips: reload App Information before each language, or saving fails with "something went wrong". A
  button that reads "Saved" (App Information) or stays greyed out (version page) means it worked. A new language shows
  the English pictures until it has its own.
- Goes live by itself once Apple approves it. Still to do: the 60 fps check on a real iPhone or iPad.

## Version 2.1.0 (build 13, sent for review 2027-01-01, withdrawn 2027-01-02, never live)

- New "What's New" and description in all 16 listings. Names, subtitles, keywords and promo texts are unchanged.
- The pictures are still the 2.0.0 ones, by the owner's choice, so they show the old Home.
- The notes leave out the refresh rate line: that setting is Android only (`ANDROID_ONLY` in `tool/store/app_store.py`).
- Still to do: the 60 fps check on a real iPhone or iPad.

## Version 2.2.0 (build 14, sent for review 2027-01-02)

- Took the place of 2.1.0 in App Store Connect, so iOS goes from 2.0.0 straight to 2.2.0. "What's New" therefore holds
  the news of both (`SKIPPED` in `tool/store/app_store.py`).
- Pictures still from 2.0.0, by the owner's choice.
- New "What's New" and description in all 16 listings (`app_store_listing.json`). Names, subtitles, keywords and promo
  texts are unchanged.
- App Privacy labels published 2027-01-02: Device ID is now also used for App Functionality and Developer's Advertising
  or Marketing, and linked to the user.
- Review notes: pushes are optional and asked for only after the player turns them on. News is off by default.

## Firebase (iOS)

- iOS app: App Store ID 6837629101 and Team ID set.
- Auth > Apple: OAuth code flow config left empty (needs a Services ID). Optional: account deletion still works
  without it since build 8; filling it in only makes the Apple token revocation succeed.
- Cloud Messaging: the team-wide APNs key `D3QR552KKZ` is uploaded, for development and production.

## Signing and keys

Kept in `~/Certificates & Documents/Apple Signing/` (not in this public repo):

- `Jadewell.mobileprovision`: App Store distribution profile "Jadewell App Store"
  (Apple Distribution certificate, expires 2027-06-09).
- `Jadewell_SignInWithApple_AuthKey_JKXMPGAMAY.p8`: Sign in with Apple key, Key ID `JKXMPGAMAY`,
  primary App ID `com.pranta.jadewell`. Goes into Firebase Console > Authentication > Apple
  (with Team ID 9M6X7M798T); needed for account-deletion token revocation (`docs/IOS_HANDOFF.md`).
- Push (APNs): the team has hit Apple's limit on team-scoped APNs keys, so use the existing
  team-wide key `D3QR552KKZ` (`~/MyAppsAppleKeys/All_App_APN_AuthKey_D3QR552KKZ.p8`) in Firebase.

## Building the IPA for Transporter

```sh
flutter build ipa --release --export-options-plist=ios/ExportOptions.plist
```

`ios/ExportOptions.plist` (no secrets in it): `method` app-store-connect, `signingStyle` manual, `teamID` 9M6X7M798T,
`signingCertificate` "Apple Distribution", `provisioningProfiles` { com.pranta.jadewell: "Jadewell App Store" }.
Output: `build/ios/ipa/Jadewell.ipa`. `ITSAppUsesNonExemptEncryption` is `false` in Info.plist,
so no export-compliance question per build.

## Screenshots

From 2.0.0 they are generated (`../AUTOPILOT.md`, section 2). What follows is the old purple design.

Raw captures in `app-store-screenshots/`:
- `iphone/`: 1320×2868 (6.9" display, iPhone 17 Pro Max)
- `ipad/`: 2064×2752 (13" display, iPad Pro 13" M5)
