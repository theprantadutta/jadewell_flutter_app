# Analytics

Firebase Analytics (GA4 property `jadewell-c6647`, release builds only) behind
`AnalyticsService` (`lib/platform/analytics/`). Every event, param and user
property goes through `AnalyticsSanitizer`: valid names, no PII, values capped.
Debug/profile builds print what release would send (`analytics: ...` in logcat).

## Events

| Event | Params | When |
|---|---|---|
| `app_open` | | Splash, once per launch |
| `onboarding_step` | `flow`, `step` | First run: each tutorial lesson shown for the first time (see "First run" below) |
| `onboarding_complete` | `flow`, `step`, `skipped` | First run done (see "First run" below) |
| `coach_complete` | `layout_id`, `time_ms` | First match on the starter board under the first-move coach (not after a finished tutorial) |
| `how_to_play_open` | `source` (`settings`) | Settings → How to play opened (the tutorial, replayed) |
| `layout_start` | `layout_id`, `daily`, `tiles`, `lifetime_clears`, `days_since_install`, `resumed` or `restart` | Board dealt, resumed or restarted |
| `board_cleared` | `layout_id`, `daily`, `tiles`, `lifetime_clears`, `days_since_install`, `time_ms`, `hints`, `undos`, `shuffles`, `stars` | Board cleared |
| `board_abandon` | `layout_id`, `daily`, `tiles`, `lifetime_clears`, `days_since_install`, `tiles_left`, `time_ms`, `trigger` (`background` / `quit` / `restart`), `deadlocked` (0/1), `hints`, `undos`, `shuffles` | Left mid-board; at most once per attempt (see "Board attempts") |
| `hint_used` | `layout_id`, `kind` (`free` / `rewarded` = after a video / `plus` = the same extra hint through Jadewell Plus, no video) | A hint was shown. Not sent when Hint finds no pair (that opens the No-moves sheet: `no_moves_choice` with `source: hint`) |
| `shuffle_used` | `layout_id`, `kind` (`free` = a shuffle credit, `rewarded` = after a video, `plus` = the same extra shuffle through Jadewell Plus, `deadlock` = the always-free shuffle on the No-moves sheet) | |
| `undo_used` | `layout_id` | |
| `second_chance` | `layout_id`, `kind` (`rewarded` / `plus`) | Second chance paid out |
| `deadlock_shown` | `layout_id`, `tiles_left` | |
| `no_moves_choice` | `layout_id`, `choice` (`shuffle` / `undo` / `restart` / `dismissed`), `source` (`auto` = the board deadlocked, `hint`, `shuffle` = the button opened it), `tiles_left` | The player answered the No-moves sheet |
| `reward_offer` | `layout_id` (all but `streak_repair`), `kind` (`hint` / `shuffle` / `second_chance` / `head_start` / `unlock` / `streak_repair`), `result` (`shown` / `accepted` / `declined` / `unavailable` / `plus` / `limit`: the board's extra help was used up, so a toast showed instead of an offer) | See "Reward offers" |
| `daily_start` | `layout_id`, `replay` (0/1: today's daily already cleared, an unranked replay), `resumed` (0/1: a saved daily continued) | Daily board opened. Count new daily starts with `resumed = 0` |
| `daily_complete` | `layout_id`, `time_ms`, `stars`, `streak` (daily streak after this clear; left out if it can't be read) | Daily cleared |
| `stars_earned` | `layout_id`, `stars` | |
| `streak_lost` | `streak` (the length the missed day broke) | A broken streak was first noticed (the repair card appeared), once per missed day per device |
| `streak_repaired` | `restored_streak` | |
| `layout_unlock_ad` | `layout_id` | Unlock sheet: the player chose to watch a video to unlock a layout |
| `friend_added` | `via` (`code` = request auto-accepted by friend code, `request` = an incoming request accepted) | |
| `app_shared` | `source` (`settings`), `result` (`shared` / `dismissed` / `unavailable` / `copied`) | Settings → Share Jadewell finished. Android reports `unavailable` for most targets (it can't tell), so read `shared` as a floor; `copied` = no share sheet, the link went to the clipboard |
| `rate_tap` | `result` (`opened` / `failed`) | Settings → Rate Jadewell |
| `review_prompt` | `result` (`requested`) | The automatic in-app review sheet was requested after a clear (`ReviewPrompter`). The stores never report whether it showed or what the player chose, so `requested` is the only value |
| `account_linked` | `provider` | |
| `account_link_failed` | `provider` (`google` / `apple` / `email`), `kind` (AuthErrorKind: `cancelled`, `credentialInUse`, `emailInUse`, `invalidCredentials`, `weakPassword`, `invalidEmail`, `network`, `unsupported`, `unknown`), `flow` (`link` = adding it to this account, `sign_in` = switching to the existing account) | Linking or switching failed (`cancelled` included) |
| `sign_out` | | Signed out (back to a new guest) |
| `account_deleted` | | Account deleted on the server and the device wiped |
| `settings_changed` | `setting`, `setting_value` (switches `1`/`0`; `theme` `light`/`dark`/`system`; `tile_size` `small`/`medium`/`large`; `language` the language code, or `system` for the device's; `refresh_rate` the Hz as text, or `auto`; none for `reset_progress`) | Settings change. `daily_reminder` is logged once the outcome is known: `setting_value` = whether reminders ended up on (a refused OS dialog gives `0`). Named `setting_value`, not `value`, because GA4 treats `value` as monetary |
| `iap_view` | `source` (`settings` / `cleared` / `reward_sheet` / `unlock_sheet` / `direct`), `state` (`ready` / `unavailable` / `owned`) | Purchase screen opened (docs/IAP.md) |
| `iap_start`, `iap_cancel`, `iap_pending` | `product` (`remove_ads` / `plus`) | |
| `iap_success` | `product`, `verified` (1/0), `value` (double, store price), `currency` | Bought (granted; verified or queued) |
| `iap_error` | `code`, `product` (when it concerns one) | |
| `iap_dismiss` | `source`, `selected` (`plus` / `remove_ads` / `none`) | Purchase screen closed without buying |
| `iap_restore` | `result` (`restored` / `nothing` / `unavailable` = store unreachable and not owned / `failed`) | Restore purchases |
| `ad_gate` | `trigger`, `reason`, `daily` | Every ad decision (docs/ADS.md) |
| `ad_shown` | `format`, `placement`, `reason` | |
| `jw_ad_reward` | `placement`, `format` | |
| `ad_load_failed` | `format`, `code`, `message`, `attempt` | Each failed load, retries included |
| `ad_load_stats` | `format`, `requested`, `filled`, `failed` | Loads since the last trip to the background, one event per format, sent when the app is backgrounded. `filled` ÷ `requested` is the fill rate |
| `ad_revenue` | `format`, `placement`, `ad_source` (the network that paid), `value_micros`, `currency`, `precision` | AdMob paid event |
| `more_games` | `stage`, `source` (`opened` only), `game` (all other stages) | Settings → More games; see "More games" below |

`lifetime_clears` is the number of boards the player has cleared (counting this
one on `board_cleared`), so `lifetime_clears = 0` on `layout_start` /
`board_abandon` isolates players who have never finished a board.

`days_since_install` is whole local calendar days since this install's first
launch (0 on the install day), so day-0 boards can be split out. The first
launch is stored in SharedPreferences `install_first_launch_ms` by
`InstallIdentity.load()`; installs older than 1.1.0 get the date of their
first 1.1.0 launch, so their early values are low (filter on app version).

## Board attempts

An attempt is one deal: a board dealt or resumed, until it is cleared,
restarted or replaced. `board_abandon` fires at most once per attempt, for
whatever comes first: `background` (the app went to the background mid-board),
`quit` (left the board) or `restart` (the attempt was replaced by a new deal).
A player who backgrounds, comes back and later quits logs one abandon. A
player who backgrounds and comes back to clear it logs `board_abandon`
(`background`) and then `board_cleared` for the same attempt; compare per
attempt with care. `deadlocked = 1` when the No-moves state was hit during
the attempt; `hints`, `undos`, `shuffles` are what was used so far.

**Abandoned results on the backend.** An attempt that truly ends without a
clear is also queued to `POST /sync/batch` as a `game_result` with
`outcome: abandoned` (same payload as a clear: `result_id`, `layout_id`,
`seed`, `generator_version`, `time_ms`, `stars` = 0, `hints_used`, `undos`,
`shuffles_used`, `tiles_matched`, `longest_streak`, `played_at`, `daily_date`
for a daily). That happens, after at least one move, on a restart and when
the board is left (back, or quitting a board stuck on No moves). The board
stays saved, so a later resume is a new attempt: if it is cleared, the
backend sees one abandoned and one cleared attempt. Backgrounding the app is
not an abandon for the backend (players come back from calls), and a stale
daily overwritten the next day is not sent. From 1.1.1 on, the dashboard's
clear rate (clears / (clears + abandoned)) therefore reads as clears per
board session. Abandoned results go through `ProgressRepository.recordAbandoned`,
which only enqueues: no local result row, progress, stats, streak or best
changes.

## Reward offers

`reward_offer` follows each rewarded-video offer: `shown` when it appears,
then one of `accepted` (the video paid out and the reward was granted),
`declined` (closed, "Not now", or the "Get Plus" link) or `unavailable` (the
player chose to watch but the ad failed or paid nothing; a toast says
why). `limit`: this board's 3 extras are used up, so only a toast showed. `plus` = granted
through Jadewell Plus without a video (docs/ADS.md, "Jadewell Plus").

- `hint`, `shuffle`: the board's video offer sheet, after the free ones are spent.
- `second_chance`: the offer on a resumed board (`second_chance` is still
  logged when it pays out).
- `streak_repair`: `shown` once per missed day per device (with
  `streak_lost`), then `accepted` / `unavailable` per tap on the card (the
  card has no decline button).
- `head_start`: the cleared-screen offer (`layout_id` = the board just cleared).
- `unlock`: the unlock sheet for a locked layout (`layout_unlock_ad` still
  marks a granted unlock).
- Plus vs video: compare `result = plus` with `accepted`; `hint_used` /
  `shuffle_used` `kind = plus` and `second_chance` `kind = plus` give the same
  split for the rewards themselves.

## First run (tutorial, then the starter board; after 2.0.0)

A new player (`onboarding_done` unset) goes from the splash to the tutorial
(`lib/ui/screens/onboarding/`): four short lessons with real tiles to tap
(1 match a pair, 2 free tiles, 3 flowers and seasons, 4 Hint, Undo and
Shuffle). Finishing, skipping or backing out of it all open the starter board.
Settings → How to play replays it and logs only `how_to_play_open`. Practice
moves log nothing and are never saved.

- `onboarding_step` (`flow = tutorial`, `step` 1–4): a lesson shown for the
  first time. Going back to an earlier one logs nothing.
- `onboarding_complete` (`flow = tutorial`, `step` = the lesson it ended on,
  `skipped` = true for Skip or Back, false for the last page's Play button).
  An app closed halfway sends steps but no `onboarding_complete`.
- `onboarding_done` is set as soon as the tutorial is on screen, so it is never
  forced twice. If settings can't be read in time the splash goes home and
  writes nothing.
- After a finished tutorial the starter board has no first-move coach (glowing
  pair and "Tap two matching free tiles"), so no `coach_complete` either.
  After a skip the coach stays.
- Earlier versions: 1.0.7 to 2.0.0 went straight to the starter board and sent
  `flow = play_first`, `skipped = false`, `step = 0`. Up to 1.0.6 there were
  static pages: `step` 1–3 without `flow`. Filter on `flow` to separate them.
- `coach_complete` marks the first match (`time_ms` = board time to it). It is
  logged at most once per board and only on the starter board for a player with
  `lifetime_clears = 0`.
- The warm-up boards' `layout_start`, `board_cleared` and `board_abandon` carry
  their `layout_id` and `tiles` like any board. From 1.1.1 a new player starts
  on `seedling` (16 flat tiles, every tile free, a pulsing ring on the tile
  to tap), then `sprout` (40 tiles), then the collection. Up to 1.1.0 the
  first board was `sprout`.

**To register in GA4** (event-scoped dimensions; the lead does this): `flow`,
`source`. `time_ms` on `coach_complete` is already a registered metric.

## User properties

Sent only when the value changes. From `PlatformBridge`: `account` (guest,
google, apple, other), `ads_removed` (0/1: Remove ads or Plus owned), `plus` (0/1: Jadewell Plus owned), `onboarding_done` (0/1), `theme`
(system/light/dark). From `DiagnosticsBridge` (`lib/state/diagnostics_bridge.dart`):

- `reminders`: `on` (setting on and the OS allows it), `off` (setting off, or
  notifications unsupported), `blocked` (setting on but no OS permission:
  refused, or not asked yet).
- `streak_bucket`: daily streak in bands `0`, `1-2`, `3-6`, `7-29`, `30+`.
- `clears_bucket`: boards cleared in bands `0`, `1-4`, `5-19`, `20-99`, `100+`.

No `install_week` property: GA4 cohorts by first-open week already do that.

## GA4 setup (done 2026-11-25)

Custom definitions only collect from the day they are registered. When adding a
param that should be reportable, register it in GA4 Admin → Data display →
Custom definitions in the same change.

- **Event-scoped dimensions:** `layout_id`, `tiles`, `lifetime_clears`, `daily`,
  `resumed`, `restart`, `trigger`, `stars`, `kind`, `step`, `skipped`, `setting`,
  `result`, `provider`, `via`, `format`, `code`, `message`, `attempt`, `reason`,
  `placement`, `verified`, `restored_streak`.
- **User-scoped dimensions:** `account`, `ads_removed`, `onboarding_done`, `theme`.
- **Custom metrics:** `time_ms` (milliseconds), `tiles_left`, `hints`, `undos`,
  `shuffles`, `value_micros` (standard).
- **Key events:** `first_open` (default), `onboarding_complete`, `board_cleared`,
  `daily_complete`, `account_linked`. Star `iap_success` in Admin → Events once
  the first purchase has been logged (it can't be starred before it exists).

## To register in GA4 (from 1.1.0)

Admin → Data display → Custom definitions. Names already registered (see
above) need nothing; register these, or nothing collects for them:

- **Event-scoped dimensions:** `deadlocked`, `days_since_install`, `replay`,
  `streak`, `choice`, `setting_value`, and, if not done yet from earlier
  changes, `flow`, `source`, `variant`, `day`.
- **User-scoped dimensions:** `reminders`, `streak_bucket`, `clears_bucket`.
- **Custom metrics:** none new (`hints`, `undos`, `shuffles`, `tiles_left`,
  `time_ms` on `board_abandon` reuse the registered ones; `hours_ahead` if
  not done yet).
- Already registered and now carrying more values: `kind` (reward kinds,
  AuthErrorKind names), `result` (`reward_offer`, `rate_tap`, `app_shared`),
  `provider`, `trigger` (`restart`).

## Screen views

`screen_view` comes from the router only (`AnalyticsRouteObserver`); the
Android SDK's automatic Activity screen reporting is off
(`google_analytics_automatic_screen_reporting_enabled = false` in the
manifest), so there is no `MainActivity` screen. Screen names are the
go_router route names; the legal route adds the document: `legal_privacy`,
`legal_terms`, `legal_refund`. Settings → More games is `more_games`.

## Crashlytics

Release builds only, behind `CrashReporter` (`lib/platform/crash/`:
Crashlytics in release, debug-print in debug/profile, no-op in tests;
`crashReporterProvider`). The data layer reports through `ErrorSink`
(`lib/data/diagnostics/`), which `CrashReporter` extends.

- **Fatal:** Flutter framework errors (`FlutterError.onError`) and a start-up
  failure after Firebase is up (before `runApp`). Uncaught async errors
  (`PlatformDispatcher.onError`) are non-fatal (`uncaught_async`): the app
  keeps running. A missing `config.env` no longer stops start-up (defaults
  apply) and is a `startup_env` non-fatal.
- **User id:** the anonymous install id (`InstallIdentity.installId`), never
  an e-mail, user name or Firebase uid.
- **Custom keys:** `route` (screen name), `layout_id`, `daily`, `tiles_left`,
  `lifetime_clears` (the board, set on load, pause, background, deadlock and
  clear), `ads_removed`, `account`, `tile_size`, `locale`.
- **Breadcrumbs:** every analytics event (name plus short params such as
  `layout_id`, `trigger`, `kind`, `result`, `format`, `placement`, `code`) and
  every screen view (`BreadcrumbAnalytics`), plus store notes from IAP.
- **Non-fatals** (reason → where), at most 3 per reason per session:
  `game_load`, `game_save_corrupt`, `game_record_result`, `game_storage`,
  `game_lifetime_clears`, `game_deal_isolate`, `analytics_log`,
  `ad_rewarded_throw`, `ad_second_chance_throw`, `ad_streak_repair_throw`,
  `iap_*` (purchase service catches), `api_serverUnavailable`,
  `api_badResponse`, `api_unknown_error` (never offline, timeouts, 401 or
  validation answers; the path has ids replaced by `:id`), `sync_rejected`
  (an outbox item the server refused, with `kind` and the server's reason),
  `sync_drain`, `db_progress` / `db_stats` / `db_daily` / `db_streak_offer`
  (read models), `startup_sign_in` (not when offline),
  `session_guest_after_delete`, `notifications_*`, `splash_settings`,
  `tutorial_save_onboarding`, `splash_starter_board`.

## API headers

Every request carries `X-Install-Id`, `X-App-Version`, `X-App-Build`,
`X-Platform`, `X-Locale` (device locale, e.g. `en_US`) and, once known,
`X-Reminders` (`on` / `off` / `blocked`, as the user property).

## What to look at

1. **First-board funnel** (Explore → Funnel): `first_open` → `onboarding_complete`
   → `layout_start` → `board_cleared` with
   `lifetime_clears = 1`. This is the number to move first. From the release after 1.0.6 the first
   board is the 40-tile starter (`layout_id = sprout`); from 1.1.1 it is the
   16-tile `seedling`, followed by `sprout`.
2. **Where boards are left:** `board_abandon` by `layout_id`, `tiles`,
   `tiles_left`, `lifetime_clears`, `deadlocked` and `days_since_install`
   (day 0 = install day); `no_moves_choice` for what players do when stuck.
3. **Onboarding drop-off:** `onboarding_step` by `step` and
   `onboarding_complete` by `skipped` and `step`, with `flow = tutorial`.
   Versions 1.0.7 to 2.0.0 had no intro: look at `coach_complete` vs
   `board_abandon` on the first board (`sprout`, `seedling` from 1.1.1). Also
   `how_to_play_open` for who wants the rules.
4. **Retention:** Reports → Retention, and Explore → Cohort by first-session week.
5. **Ad health:** `ad_load_failed` by `format` × `code` × `message` (code 3 =
   no fill, which is normal for a new app; anything else is a setup problem) and
   by `attempt` (retries inflate the raw count).
6. **Revenue:** AdMob for money; `ad_revenue` × `format`, `placement` or `ad_source` here for per-user value and for what each offer earns.
   Register in GA4: `ad_source` (dimension), `requested`, `filled`, `failed` (metrics).

Closed-testing data is noisy: Play pre-launch devices (`app_clear_data`, US/NL/SG
traffic) and tester-exchange installs inflate users and deflate engagement.
Compare by app version and country before drawing conclusions.

## Daily reminder (local notifications)

**How the permission is asked** (Apple's guidance: ask in context, explain the
value in Jadewell's own UI first, and keep the one-shot OS dialog for an
explicit yes). The primer sheet "Never miss a daily board" lists three benefits
and offers "Turn on reminders" / "Not now"; only "Turn on reminders" shows the
OS dialog, so "Not now" leaves it unused for later.

- **Home, by itself:** never on the cleared screen. It opens on Home ~900 ms
  after Home appears, only while Home is the current route (nothing pushed or
  open on top), once the player has cleared at least one board (the Sprout
  warm-up counts), with the setting on and the OS permission missing, at most
  once per app session, and never in a session where the in-app review was
  requested. Ask 1 comes on the first Home visit after the first clear. After
  "Not now" there is at most one more ask (ask 2), no sooner than 3 days later
  AND after 3 more clears. After that, a yes, or an OS refusal, Home never asks
  again. Rules: `ReminderPromptPolicy` (`lib/state/reminder_policy.dart`);
  history in SharedPreferences (`reminder.asks`, `reminder.lastAskMs`,
  `reminder.clearsAtAsk`, `reminder.accepted`, `reminder.osDenied`; the old
  cleared-screen ask's `reminder.decided` migrates to one answer given).
- **Settings → Daily reminder:** switching it on while the OS permission is
  missing opens the same primer; "Not now" leaves it off (and counts as an
  answer for the Home rules). Once the OS has said no, the switch skips the
  primer, asks the OS directly and, if it is still blocked, shows a toast
  pointing to the phone's settings.

| Event | Params | When |
|---|---|---|
| `reminder_prompt` | `result` (`accepted` / `declined` / `os_denied`), `source` (`home` / `cleared` / `settings`), `attempt` (int, which answer this is: 1 or 2 from Home or the cleared screen; Settings can go higher) | The player answered the reminder primer on Home, on the cleared screen or in Settings (`declined` = Not now or dismissed; `os_denied` = Turn on reminders, then the OS dialog said no or is blocked), or switched Settings → Daily reminder on after an earlier OS refusal (no primer then). Earlier builds (cleared-screen ask) logged `source: cleared` without `attempt` |
| `reminder_scheduled` | `hours_ahead` (int, hours until the day-1 reminder), `variant` (`streak` / `daily`) | The app went to the background and reminders were (re)scheduled. Fires on every background, so use it for counts per user, not per session |
| `reminder_open` | `day` (1–3, which reminder of the chain), `variant` (`streak` / `daily` / `comeback`) | The app was launched or brought back by tapping a reminder (`notification_open` is reserved by Firebase) |

Settings → Daily reminder also logs the existing `settings_changed` with `setting: daily_reminder` and `setting_value` (1/0, once the outcome is known).

**To register in GA4** (Admin → Custom definitions, event-scoped custom dimensions; the lead does this):

- `result` (dimension)
- `source` (dimension)
- `attempt` (dimension; already registered for `ad_load_failed`, same meaning "try number")
- `variant` (dimension)
- `day` (dimension)
- `hours_ahead` (custom metric, unit: standard)

Skip any that are already registered for another event: GA4 custom definitions are per parameter name, not per event.

| `push_open` | `type` (`friend_request` / `friend_accepted` / `win_back` / `announcement`) | A server push was tapped (also one shown while the app was open) |

Mark `reminder_open` as a key event if reminder-driven sessions should show up in the acquisition reports.

## In-app updates (Play, Android)

**Flow** (`UpdatePolicy` in `lib/state/update_policy.dart`, `AppUpdateController`
in `lib/state/store_listing_controller.dart`, Home's `HomePromptQueue`). One
check per app session, started after Home's first frame (never at start-up, in a
board, or on resume), with a 5 s timeout; skipped in debug builds and off
Android. A finished background download is installed right there (the app
restarts). A release with update priority >= 4 opens Play's full-screen update
with no Later. Otherwise Home shows "Update available" (Update now / Later):
Update now runs Play's full-screen update, which installs and reopens the app by
itself; Later, back, a tap outside, or backing out of Play's screen snooze the
offer for 48 h (`update.snoozeUntilMs` in SharedPreferences). The offer is the
first prompt on Home: when it (or Play's urgent screen) shows, the reminder
primer waits for another session. Settings → App updates checks on demand.

| Event | Params | When |
|---|---|---|
| `app_update` | `stage`, `result` (some stages) | See stages below |

`stage` values:

- `required`: this version is below the minimum on the dashboard (App releases); the dialog without Later is due.
- `store_opened`: the store page was opened for the update (iOS, or Android when Play's update failed); `result` = `opened` / `failed`.
- `offered`: the "Update available" dialog is on screen (logged when shown, not when decided).
- `accepted`: Update now tapped.
- `snoozed`: Later, back or a tap outside.
- `urgent`: a priority >= 4 release; Play's full-screen update opened without asking.
- `immediate_result`: Play's full-screen update returned; `result` = `success` / `userDeniedUpdate` / `inAppUpdateFailed` / `error`. `userDeniedUpdate` also snoozes. On `success` Play usually restarts the app before the event is sent, so expect few of them.
- `auto_completed`: a finished background download was installed on Home; `result` = `home`.
- `manual_check`: Settings → App updates; `result` = `up_to_date` / `available` / `downloading` / `downloaded` / `unavailable`.

**To register in GA4** (event-scoped custom dimension; the lead does this):
`stage`. `result` is already registered (GA4 Setup above), so skip it.

**What to look at:** `offered` → `accepted` → `immediate_result` by `result`, and
the share of active users on the latest version (Play Console → Statistics →
App version) before and after this change.

**Testing:** only builds installed from Play (internal testing track or
internal app sharing) with a higher versionCode on that track get an answer;
`flutter run` and sideloaded builds always see no update, and debug builds
skip the check.

## Ad safety (2026-12)

Logged by `AdServiceImpl` (docs/ADS.md, "Ad safety"). Names and values stay inside GA4's limits (names ≤ 40 characters, values ≤ 100).

| Event | Params | When |
|---|---|---|
| `ad_show_failed` | `format`, `placement`, `code` | A loaded ad failed to show (`onAdFailedToShowFullScreenContent`; `code` is the SDK's, -1 when `show()` threw) |
| `ad_unavailable` | `placement`, `reason` | An opt-in rewarded request returned false without showing anything: `not_loaded` (no fill within 5 s), `not_ready` (SDK not started, or another ad on screen), `consent` (consent does not allow ad requests), `capped` (a rewarded cap, below) |
| `ad_dismissed_no_reward` | `placement`, `format` | A rewarded ad was closed before it paid out (after the 1 s grace for a late earn event) |
| `ad_consent` | `can_request` (0/1), `status` (`obtained`, `required`, `not_required`, `unknown`, `error`) | Once per app session, after the UMP step at start-up |

`ad_gate` gains two values: `reason` `board_active` (trigger `app_resumed`: an app open ad was skipped because a board was on screen) and `reason` `cap` with trigger `opt_in`, plus `scope` (`board` / `day`) and `placement`, when a rewarded cap refused a request.

**To register in GA4** (event-scoped custom dimensions, skip any already registered): `scope`, `status`, `can_request`. `format`, `placement`, `reason` and `code` already exist for the other ad events.

What to look at: `ad_unavailable` by `reason` (a high `not_loaded` share means fill problems, `capped` should stay rare); `ad_dismissed_no_reward` ÷ `ad_shown` (format rewarded) for how often players bail out of a video; `ad_consent` `can_request = 0` share by country.

## Jadewell Plus and the purchase screen (feat/plus)

Two products (Remove ads, Jadewell Plus); see docs/IAP.md for the flow and
the `iap_*` parameters above. `review_prompt` (`result: requested`) is logged
when the automatic review sheet is requested.

**Purchase event decision:** no GA4 `purchase` event is logged. Store
purchases already arrive as the automatic `in_app_purchase` event with
revenue; a manual `purchase` would double it. `iap_success` carries `value`
(the reserved monetary param) and `currency`.

**To register in GA4** (Admin → Custom definitions; skip any already registered):

- Event-scoped dimensions: `product`, `state`, `selected`, `currency`.
  `source`, `kind`, `result`, `code` and `verified` exist already (register
  `verified` too if it was never added).
- User-scoped dimension: `plus`.
- `value` is GA4's standard monetary parameter; nothing to register.
- Optional: mark `iap_success` as a key event (if not starred yet).

## More games (cross-promotion)

Settings → More games lists the owner's other games (docs/CROSS_PROMO.md). One
event, `more_games`, by `stage`; the screen is `screen_view` `more_games`.

| `stage` | Params | When |
|---|---|---|
| `opened` | `source` (`settings`; `developer` from Meet the developer; `direct` if the route is opened any other way) | The screen opened, once per visit |
| `shown` | `game` | A card was first built (the list builds cards as they come near the screen), once per game per visit |
| `tapped` | `game` | The card or its Get button was tapped |
| `open_failed` | `game` | The store link could not be opened (a toast says so) |

`game` ids: `snake_classic`, `cosmo_strike`, `sunstone`, `pourfect`,
`screw_out`, `gridwell`, `featherwell`.

**What to look at:** `opened` per active user (how many find it); tap rate per
game = `tapped` ÷ `shown`; `open_failed` should stay near zero. Installs come
from each game's own store console (Play referrer `utm_source = jadewell`,
App Store campaign `jadewell_more_games`).

**To register in GA4** (event-scoped custom dimensions; skip any already
registered): `game`, and `stage` / `source` if they were not added yet with
`app_update` and `how_to_play_open`.
