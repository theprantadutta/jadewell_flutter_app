# iOS handoff (for the macOS session)

Demo mode, store screenshots, keyword research and the owner's rules are in `docs/AUTOPILOT.md`.

All iOS code and config is written on Windows; building, signing and testing happen on the Mac. This file collects everything the Mac session needs. It grows as phases land.

## Next Mac session: release 2.2.0 (14) on iOS

**Result, 2027-01-02 (Mac, no real iPhone or iPad available):** steps 1 to 5, 8 and 9 are done. 2.1.0 was still waiting
for review and was replaced by 2.2.0. On the iPhone 17 simulator (iOS 27, debug) the tutorial, Settings, the permission
alert, the update check and a board work, and a tapped test push (`xcrun simctl push`) opens Friends with the app closed
or on Home and never leaves a board. iPad Pro 13": start and Home only. **Still open:** a real push from the server to a
real iPhone, the 60 fps check (steps 6 and 7), and step 10 once 2.2.0 is live.

Written 2027-01-02. The App Store has 2.0.0; 2.1.0 (13) was sent for review on 2027-01-01, check how that ended first.
Android 2.1.0 (13) is live on Google Play, and 2.2.0 (14) was sent for review there on 2027-01-02 with its release
notes, the new description in 16 languages and an updated Data safety form. Nothing below has run on an iPhone yet. Do it in this order:

1. `git pull` here and in `jadewell-dotnet-api`. Use Flutter 3.50.3 or newer, then `flutter clean && flutter pub get`.
   Every package moved to its newest version (Firebase iOS SDK 13.3, flutter_inapp_purchase 11.9), so let Xcode
   resolve the Swift packages again. Deployment target stays iOS 15.0.
2. Check the gitignored files are there (table below): `config.env`, `lib/firebase_options.dart`,
   `ios/Runner/GoogleService-Info.plist`, `ios/Flutter/Ads.xcconfig`, `lib/platform/ads/ad_ids.dart`.
3. `flutter gen-l10n`, `flutter analyze`, `flutter test`.
4. Apple push key: Firebase Console > Project settings > Cloud Messaging > the iOS app > upload the team key
   `D3QR552KKZ` (where it is: `docs/store/APP_STORE.md`, "Signing and keys"). Ask the owner before uploading.
5. Apple Developer > Identifiers > `com.pranta.jadewell`: Push Notifications on. If it was off, regenerate and
   download the "Jadewell App Store" profile; the old one does not contain `aps-environment`.
6. Run on a real iPhone (pushes need one) and go through "Push notifications and app updates" at the end of this file.
7. **60 fps first** (owner's rule): `flutter run --profile --dart-define=JW_DEMO=true -d <device>`, splash included.
   Also still open from 2.0.0 and 2.1.0. No upload before it passes.
8. Build the IPA (`docs/store/APP_STORE.md`, "Building the IPA"). In the built app check
   `codesign -d --entitlements - Payload/Runner.app`: `aps-environment` must be `production`. The file in the repo
   says `development`; the export is expected to change it with the store profile, so look, don't assume.
9. App Store Connect: new version 2.2.0, texts from `docs/store/app_store_listing.json` (already 2.2.0), including the
   **description**: it no longer says offered videos are "always your choice". Add the notification data to the App
   Privacy labels: Device ID, used for App Functionality (friend pushes) and Developer's Advertising or Marketing (news),
   linked to the player. In Play's Data safety form the same ID got "App functionality" and "Developer communications".
   Check first that legal.pranta.dev/jadewell/privacy shows policy 1.3; on 2027-01-02 it still showed 1.2. Send for review only with the owner's OK.
10. Once 2.2.0 is **live in the App Store**, set iOS "Latest version" to 2.2.0 on the dashboard (App releases). Players
    from 2.2.0 on then hear about later versions. Leave "Minimum version" alone: it locks people out. 2.0.0 and 2.1.0
    have no such check, so they never show the prompt.

How a push reaches a phone: the app registers with its Firebase **installation ID** (not the old FCM token) and sends it
to `POST /api/v1/notifications/token`. Code: `lib/platform/push/`, `lib/state/push_controller.dart`,
`lib/state/app_release_policy.dart`, `pushTapAction` in `lib/app.dart`.

## Secrets and IDs that are NOT in this public repo

| What | Where to get it | Where it goes |
|---|---|---|
| AdMob app IDs + ad unit IDs (Android and iOS) | Private backend repo: `jadewell-dotnet-api/docs/ADMOB-IDS.txt` (also `ADMOB-NOTE.txt` at this repo's root on the Windows machine, gitignored) | iOS app ID → the gitignored ads xcconfig read by `Info.plist` (`GADApplicationIdentifier`); unit IDs → `lib/platform/ads/ad_ids.dart` (gitignored, template `ad_ids.example.dart`) |
| `GoogleService-Info.plist` / `firebase_options.dart` | `flutterfire configure --project=jadewell-c6647` | `ios/Runner/`, `lib/` (both gitignored) |
| `config.env` (Google web client id, API URLs) | Copy `config.env.example` to `config.env`, fill from the Windows machine | repo root (gitignored, shipped as an asset) |

## Checklist (filled in as phases land)

- [ ] `flutterfire configure` for iOS
- [ ] Resolve Swift Package Manager dependencies, set the signing team
- [ ] Capabilities: Sign in with Apple, Push Notifications, Associated Domains (`applinks:jadewell.pranta.dev`), In-App Purchase
- [ ] Upload the APNs key to Firebase
- [ ] StoreKit product `com.pranta.jadewell.remove_ads` (non-consumable, $1.99)
- [ ] Ads (see `docs/ADS.md`): on the Mac, put `ADMOB-NOTE.txt` at the repo root (or use the backend copy) and run `dart run tool/gen_ad_ids.dart --note ../jadewell-dotnet-api/docs/ADMOB-IDS.txt`; it writes the gitignored `ios/Flutter/Ads.xcconfig` (`ADMOB_APP_ID`) and `lib/platform/ads/ad_ids.dart`. Without it the build compiles but uses Google's sample iOS app id (`ca-app-pub-3940256099942544~1458002511`, test ads only)
- [ ] Ads: if CocoaPods rewrites `Flutter/Debug.xcconfig` / `Release.xcconfig`, keep `ADMOB_APP_ID = <sample id>` **before** `#include? "Ads.xcconfig"` in both (later definitions win); the Profile configuration uses `Release.xcconfig`
- [ ] Ads: in a Release build, verify the built `Info.plist` has the real `GADApplicationIdentifier` (not `$(ADMOB_APP_ID)` and not the sample id); a wrong or missing one crashes the Google Mobile Ads SDK at launch
- [ ] Ads: review the ATT prompt text (`NSUserTrackingUsageDescription` in `Info.plist`) and, in AdMob → Privacy & messaging, create the IDFA explainer + GDPR messages for the iOS app
- [ ] Ads: `SKAdNetworkItems` holds Google's 50 published ids (Nov 2026, developers.google.com/admob/ios/3p-skadnetworks); re-check the list before release, no mediation partners are added
- [ ] Ads, on a device: first launch shows the UMP form (if required) then the ATT prompt once; a rewarded hint plays a test ad and grants the hint only after the reward; Settings → Ad privacy choices appears only when UMP requires it and opens the form; returning after 30+ minutes away (after 2 completed boards) may show a test App Open ad, never on a cold start
- [ ] Run the app on the simulator and a device; run goldens on macOS
- [ ] TestFlight upload
- [ ] Crashlytics: add the "Upload Crashlytics symbols" Run Script build phase to Runner (`"${PODS_ROOT}/FirebaseCrashlytics/run"`, or `${BUILD_DIR%/Build/*}/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/run` with SPM) with input files `${DWARF_DSYM_FOLDER_PATH}/${DWARF_DSYM_FILE_NAME}`, `.../Contents/Resources/DWARF/${PRODUCT_NAME}`, `.../Contents/Info.plist`, `$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/GoogleService-Info.plist`, `$(TARGET_BUILD_DIR)/$(EXECUTABLE_PATH)`; set Debug Information Format = "DWARF with dSYM File" for Release. Then force a test crash in a release build and check the Crashlytics dashboard (collection is off in debug/profile by design)
- [ ] Analytics: confirm events reach DebugView with `-FIRDebugEnabled` on a release-configured run (debug builds log to the console only via `DebugPrintAnalytics`)
- [ ] Audio: verify on a device that Jadewell's music **mixes** with Apple Music/Spotify (session = Ambient + mixWithOthers, set by `SoLoudAudioEngine`), respects the silent switch, resumes after a phone call / Siri, and pauses when backgrounded. No `UIBackgroundModes` audio entry is needed (we never play in the background)
- [ ] Haptics: check select (light), match (medium), blocked (two light ticks 60 ms apart), board cleared (success notification) on a real iPhone
- [ ] IAP (Remove ads, see `docs/IAP.md`): add the **In-App Purchase** capability to the Runner target (Signing & Capabilities); `flutter_inapp_purchase` 11.x pulls OpenIAP (StoreKit 2) through Swift Package Manager automatically, nothing to add to the project by hand (iOS 15 target is already set)
- [ ] App Store Connect: Paid Apps agreement active; create Non-Consumable `com.pranta.jadewell.remove_ads` at USD 1.99 with localization + review screenshot/notes; attach it to the first version submission
- [ ] App Store Connect: In-App Purchase key (`.p8`, Key ID, Issuer ID) → backend secrets for `POST /purchases/verify` (App Store Server API); optional App Store Server Notifications V2 URL → backend
- [ ] Optional: a StoreKit configuration file (`Products.storekit`) with `com.pranta.jadewell.remove_ads` selected in the Run scheme to test purchases on the simulator without App Store Connect
- [ ] Device test with a Sandbox account: Store shows the localized price; Buy → "Verifying…" → celebration; delete + reinstall → Restore (top right of the Remove ads screen) brings it back; with the product missing or StoreKit unavailable the screen shows "Not available yet" and nothing crashes

## Account deletion: Sign in with Apple token revocation (App Store 5.1.1(v))

Settings > Account > Delete account calls `AuthService.prepareAccountDeletion()`
before `DELETE /api/v1/auth/me`. On iOS, when the Firebase user has the
`apple.com` provider, `FirebaseAuthServiceImpl` re-authenticates with
`AppleAuthProvider` (`user.reauthenticateWithProvider`), takes
`credential.additionalUserInfo.authorizationCode` and calls
`FirebaseAuth.instance.revokeTokenWithAuthorizationCode(code)`. Backing out of the
Apple sheet cancels the whole deletion (nothing is deleted). Revocation itself is best
effort, as in the owner's other apps: if Firebase refuses (for example the Apple provider's
OAuth code flow config is incomplete), it is logged and the account is still deleted. Android and
non-Apple accounts skip this. Firebase's own user is deleted server-side (Admin
SDK), so there is no client `user.delete()`. Written blind (no iOS device on
Windows); verify on the Mac:

- [ ] Firebase console > Authentication > Sign-in method > Apple: the **Services ID,
      Apple Team ID, Key ID and private key (.p8)** are filled in. Token revocation
      needs them (without the key `revokeTokenWithAuthorizationCode` fails with
      `invalid-credential` / "missing client secret"); the native iOS sign-in itself
      works without them, so a working sign-in proves nothing here
- [ ] On an iPhone with a Sandbox/real Apple ID: Settings > Account > Continue with
      Apple (links the guest) → Delete account → confirm → the Apple sheet appears →
      approve → "Your account was deleted", Home shows a fresh guest with empty
      progress. Xcode console: no `session: delete account stopped` line
- [ ] Revocation really happened: iOS Settings > [your name] > Sign-In & Security >
      Sign in with Apple: **Jadewell is no longer listed** (may take a minute). Signing
      in with Apple again asks for name/email sharing from scratch
- [ ] Cancel the Apple sheet → nothing deleted (profile still on the Account screen,
      progress intact, no toast)
- [ ] Backend: the user row is gone (`GET /api/v1/admin/players?query=<username>`
      or the dashboard), and the Firebase console no longer lists the uid
- [ ] Edge case (known gap): an account created with Apple on iOS and deleted from an
      Android device can't revoke Apple tokens there (the authorization code only
      comes from the native iOS flow). The server data and Firebase user are still
      deleted; the user can remove Jadewell in iOS Settings > Sign in with Apple

## Orientation (portrait only)

- `Info.plist`: iPhone portrait only; iPad portrait + upside-down with `UIRequiresFullScreen = true` (required so iPad may restrict orientation; it also opts out of Split View/Slide Over, which suits a full-screen game). Verify on an iPad that rotation stays portrait and that App Store validation accepts it.
- Dart also calls `SystemChrome.setPreferredOrientations([portraitUp, portraitDown])` in `main.dart`.

## App icon (Garden Pair)

`ios/Runner/Assets.xcassets/AppIcon.appiconset` holds the Garden Pair mark in the
full legacy size set (20-1024, iPhone + iPad + marketing, opaque RGB, square
corners), rendered by `python tool/brand/generate.py`. The set has no dark or
tinted variants, so iOS derives them. Check it on the Mac in light, dark and
tinted home-screen modes.

## Splash (native koi pond)

Written on Windows; compiled and run on iOS 27 simulators (iPhone 17, iPad Pro 13") on 2026-12-29. Files: `Runner/KoiSplashView.swift`
(new, registered in `project.pbxproj`), `Runner/SceneDelegate.swift` (installs it),
`LaunchScreen.storyboard`, and the `LaunchWater` colour (light + dark) and
`LaunchBlossom` image in `Assets.xcassets`. The old `LaunchImage` and
`LaunchBackground` sets are gone.

How it works: the storyboard shows flat water with the open blossom in the middle.
`SceneDelegate` lays `KoiSplashView` over the window with the same picture, which
plays the pond in (0.64 s, Core Animation), then idles. On Flutter's first frame it
settles and crossfades (0.22 s) to the Flutter splash, which paints the same still
scene. It never takes touches and removes itself after 8 s whatever happens.

- [x] Runner compiles. If `SceneDelegate.scene(_:willConnectTo:options:)` is rejected as an override, check it against Flutter's current `FlutterSceneDelegate` docs
- [x] (iPhone simulator, debug; not yet on a real device) Cold start in light and dark: no white or black frame, the blossom doesn't jump between the storyboard and the view, and the koi scene doesn't shift on the hand-off to Flutter (use Slow Animations in the simulator)
- [x] "Jadewell" is in Outfit Bold (it is read from Flutter's assets) and lines up with Flutter's
- [ ] Settings > Accessibility > Motion > Reduce Motion: a still scene, no movement
- [ ] (iPad 13" upright checked, the rest not) iPhone SE size and an iPad, portrait and upside down: proportions match, nothing is cut off
- [ ] Taps work as soon as Home shows, and no `KoiSplashView` is left in the view hierarchy
- [ ] iOS caches launch screens: delete the app (or restart the device) if the old purple one still shows

## Daily reminder (local notifications)

`flutter_local_notifications` schedules a local reminder chain when the app goes to the background (policy in `lib/state/reminder_policy.dart`). The reminder itself needs no push, APNs or background mode (server pushes: last section). Done on Windows: `AppDelegate.swift` sets `UNUserNotificationCenter.current().delegate` (the plugin's setup step); the plugin is initialised with every `request*Permission` flag off, so iOS never asks at launch. Only the reminder primer ("Never miss a daily board" → "Turn on reminders", opened on Home or by Settings → Daily reminder) and the Settings switch after an earlier refusal call `requestPermissions(alert, sound)`. Reminders share one thread (`threadIdentifier: jadewell.daily_reminder`), so Notification Center groups them. Verify on the Mac:

- [ ] Fresh install: no notification permission alert at launch or during onboarding
- [ ] Clear the first board (the Sprout warm-up), go back to Home: ~1 s later the "Never miss a daily board" primer opens (never on the cleared screen). Not now → no iOS alert. Turn on reminders → the iOS alert; Allow → toast "Daily reminder is on"; Don't Allow → nothing more, Home never asks again, and Settings → Daily reminder stays off and switching it on shows "Notifications are off for Jadewell…" (iOS never re-shows the alert)
- [ ] Fresh install, before any Home primer: Settings → Daily reminder on opens the primer; Not now leaves it off without the iOS alert
- [ ] Quick trigger: run with `--dart-define=JW_REMINDER_DELAY_SECONDS=20` (debug/profile only), allow notifications, play a board, go to the Home Screen: the day-1 reminder arrives ~20 s later, days 2 and 3 at 40 s and 60 s; reopening the app cancels the rest
- [ ] Tap the reminder with the app suspended (on Home): the Daily screen opens; with the app killed: the app launches to Home. Both log `reminder_open`
- [ ] Reminder shows the Jadewell app icon, title/body from `app_en.arb` (`reminder*` keys); no badge is set
- [ ] Settings → Daily reminder off → nothing arrives after backgrounding (`Settings → Notifications → Jadewell` in iOS still lists the app)

## Push notifications and app updates (2027-01-02)

Written on Windows, never run on a device with iOS. Server side: backend `docs/ARCHITECTURE.md` §7.1 and §7.2.

Done: `aps-environment` in `Runner.entitlements`; `FirebaseMessagingAutoInitEnabled` = false and `FirebaseMessagingInstallationIdEnabled` = true in `Info.plist`; `FirebasePushService` switches messaging on only after the player allowed notifications, waits up to 5 s for Apple's token, registers, and the app sends the Firebase installation ID to the backend.

- [x] Firebase Console > Project settings > Cloud Messaging > iOS app: upload the team-wide APNs key `D3QR552KKZ` (`docs/store/APP_STORE.md`, "Signing and keys"). Nothing arrives on iOS without it
- [x] The App ID has Push Notifications on, and the "Jadewell App Store" provisioning profile contains `aps-environment` (download it again if not)
- [x] `pod install` / Swift packages resolve with firebase_messaging, and `flutter build ipa` passes
- [ ] Fresh install: no permission alert at launch. Turn on notifications through the primer, then from the dashboard (Notifications > a draft > Send test) send one to this player: it arrives with a sound, the right date and the Jadewell icon
- [ ] Tap it with the app killed, in the background on Home, and on a board: Friends or Daily opens in the first two; a board is never left
- [ ] App open: no banner and no sound; the notification is in Notification Center
- [ ] The daily reminder and its taps still work next to pushes (both use the notification centre delegate)
- [ ] Settings > Notifications: three switches; News alone on leaves the other two off
- [ ] App updates: on the dashboard raise iOS "latest" above the installed version (release build): Home offers the update and opens the App Store. Put it back. Never raise the minimum just to test: it blocks real players
- [ ] Settings > Rate Jadewell and Share now show on iOS and open the right page (App Store id set in `main.dart`)
- [x] App Privacy labels: add notification data (device ID for app functionality, linked to the user) and publish with this version
