# In-app purchases (Remove ads and Jadewell Plus)

Two non-consumable products, the same ids on both stores:

| | Remove ads | Jadewell Plus |
|---|---|---|
| Product id | `com.pranta.jadewell.remove_ads` | `com.pranta.jadewell.plus` |
| Type | Non-consumable (Play: one-time product, purchase option id `buy`; App Store: Non-Consumable) | same |
| Price | USD **0.99** | USD **2.99** |
| Effect | Interstitials, app open and the automatic rewarded offers (Second chance, Head start) stop. Opt-in rewarded videos (extra hint/shuffle, unlock, streak repair) stay available. | Everything in Remove ads, **plus** every rewarded placement grants its reward at once without a video (extra hints and shuffles, layout unlock, streak repair, Second chance, Head start). Same game rules and per-board caps (docs/ADS.md, "Jadewell Plus"). |

Prices are never hardcoded: the app shows the store's localized string (`Product.displayPrice`). Plus implies Remove ads (`Entitlement.adsRemoved` is true when either is owned; the backend reports `remove_ads: true` with `plus`). Owning Remove ads still lets the player buy Plus as an upgrade (the card says "Includes Remove ads"; the stores charge the full Plus price, there is no upgrade pricing for one-time products).

**Status (Dec 2026):** both products are active in Play Console (one-time, purchase option `buy`). App Store Connect: not created yet (steps below). When the store has neither product, the purchase screen shows a calm "Not available yet" card and Settings shows the row without a price. When it has only one, the screen shows only that card.

## Code map

| File | Role |
|---|---|
| `lib/platform/iap/purchase_service.dart` | `PurchaseService` interface, `StoreStatus` (sealed, every state carries `products` (id → `StoreProduct` price/micros/currency) and the `pending` set: unavailable / productMissing / loading / ready / purchasing(id) / verifying(id) / purchased(id, restored) / error(code, id)), `ProductIds` (`removeAds`, `plus`, `kindOf`), the `StoreAdapter` seam, `UnavailablePurchaseService` (default) |
| `lib/platform/iap/purchase_service_impl.dart` | The flow (below). Plugin-free, tested with a fake store |
| `lib/platform/iap/openiap_store_adapter_impl.dart` | `StoreAdapter` on `flutter_inapp_purchase` 11.4 (OpenIAP: Play Billing 9.1 / StoreKit 2) |
| `lib/platform/iap/pending_verifications.dart` | Verify-later queue and the "payment pending" set (SharedPreferences, device-only; both survive restarts) |
| `lib/data/api/purchases_api.dart` | `POST /purchases/verify`, `POST /purchases/restore`, `GET /purchases/entitlements` |
| `lib/data/repositories/entitlement_repository.dart` | Drift `entitlements` row (`remove_ads`, `plus`, each with its own verified time; schema 4) + in-memory twin. API per `EntitlementKind` |
| `lib/state/entitlement_providers.dart` | `entitlementProvider` (sync `Entitlement`: `removeAds`, `plus`, `adsRemoved`), `storeStatusProvider`, `lowestOfferPriceProvider` (Settings row), `plusPriceProvider` (Get Plus links), `startPurchases()` |
| `lib/ui/screens/store/` | Purchase screen + `StoreController` (status + entitlement → `StoreState`: view, offers with Plus first, in-flight product) |

`main.dart` overrides `purchaseServiceProvider` / `entitlementRepositoryProvider` and calls `startPurchases(container)`, which: connects to the store in the background, reconciles on every resume, merges server entitlements whenever the backend session is online for a (new) user, and feeds `entitlementProvider` into `AdService.setAdsRemoved(adsRemoved)` and `AdService.setPlus(plus)` (fires immediately with the stored values on start).

Package: `flutter_inapp_purchase` (same family as snake-classic, now on 11.x). The low-level API (`initConnection` / `fetchProducts` / `requestPurchase` / `purchaseUpdatedListener` / `finishTransaction` / `getAvailablePurchases` / `restorePurchases`) is used rather than 11.x's `createPurchaseFlow`, because our acknowledge policy (below) needs control over *when* a purchase is finished. Note: it pins `platform` < 3.2.0, so `platform` resolves to 3.1.6.

## The flow

1. **Listeners first, then `initConnection`.** StoreKit replays unfinished transactions the moment the connection opens.
2. **Fetch the products** (both ids in one request). No billing (no Play Store, sideloaded build, simulator without StoreKit config, connection error) → `StoreUnavailable`. Store answers but has no such product (Play returns an unfetched placeholder with an empty price; seen on the device in Nov 2026) → `StoreProductMissing`. Both render "Not available yet" (only when neither product loads). A product created later is picked up on the next resume (`reconcile()` re-fetches while fewer than both products are loaded).
3. **Buy** (either product; one purchase at a time) → `StorePurchasing(id)` (spinner on that card's button). The result arrives on the listeners:
   - **PURCHASED** → granted locally at once (the player paid; the Drift row is the local truth), `StoreVerifying`, then `POST /purchases/verify`.
   - **PENDING** (cash, carrier billing, parental approval) → that product shows "Payment pending". Nothing granted, nothing finished. The pending set is saved, so the badge survives a restart; it is dropped when Play no longer lists the purchase (declined/expired) or after 3 days (iOS, Ask to Buy). Play re-reports it as PURCHASED when it clears; the listener or the next resume reconcile picks it up.
   - **User cancelled** → silently back to Ready (`iap_cancel`).
   - **Already owned** → treated as a restore (owned purchases are read and run through verification).
   - **Other errors** → error state with "Try again" (`iap_error` with the store's code only).
4. **Verification verdict** (`PurchaseServiceImpl.classify`):

| Backend answer | Meaning | Local entitlement | Store transaction |
|---|---|---|---|
| 200 `state: verified` | Confirmed | granted, `verifiedAt` set | finished (acknowledged) |
| 200 `state: pending`, **404**, any other 4xx except 409, 5xx, timeout, offline, unparsable, no session yet | Verify later | stays granted | see acknowledge policy |
| 409 (servers before 2027) | Real, but bound to another of the player's accounts | stays granted, unverified | finished (acknowledged), not queued |
| 200 `state: refunded` | Refunded | revoked | iOS finished; Android left alone |
| 200 `state: invalid` | Refused | revoked if never verified | iOS finished (stops replays); Android left **unacknowledged** so Play refunds it |

   Only the server's own `refunded` / `invalid` takes a paid product away; an error status never does.

   **Bound to another account.** A purchase row belongs to the account that verified it first. After a reinstall, on a new phone or after an account switch the app has another account (often a new guest) while the Google/Apple account still owns the purchase. The server then answers `pending` without moving the purchase: the grant stays, the receipt stays queued and is asked about on every resume, and Android acknowledges it after 2 days as below. When the purchase is refunded, the server answers `refunded` to the second account too and the grant goes. (Receipts settled by an old server's 409 are not queued, so once the store stops listing them that phone never hears of a refund.)

5. **Restore** ("Restore purchase" in the screen header; restores both products, visible on both platforms; Apple requires it): `restorePurchases()` sync, then every owned purchase goes through the same verification. If the store account owns nothing, `POST /purchases/restore` with an empty list asks the backend whether this *account* owns it (e.g. bought on the other platform).
6. **Resume** (`reconcile()`): makes sure the store connection is up (the billing service can drop while the app is alive, e.g. the Play Store updating itself; `buy()` and `restore()` do the same, so "Try again" recovers), fetches products that are still missing, walks owned purchases (finishes anything verified but unfinished, verifies anything new or still queued), retries queued receipts the store no longer reports, and clears a stuck "Purchasing…" spinner 3 s after resume if the store sent no event (backing out of the Play sheet sometimes emits nothing). With a session it also asks `GET /purchases/entitlements`, at most once per 10 minutes (an error does not count), so a refund shows without restarting the app. Not while a purchase is in progress.
7. **Merging the account's entitlements** (that resume, and always after a sign-in / user change, `onSessionChanged`), per product: `true` → granted + verified; `false` → only concerns a grant that was itself server-verified:
   - the store does not list the product → revoked (refunded);
   - the store still lists it → refunded without being taken back, or bound to another account. The receipt is verified again and that verdict decides; meanwhile the product stays on;
   - the store cannot be read → nothing changes, asked again on the next resume.

   A receipt the server called `refunded` / `invalid` is not granted again while the app runs, even if the store goes on listing it, unless the server says `verified`.

   `remove_ads` is not applied from a response that also says `plus` (the backend derives it), so a separately bought Remove ads is not marked verified by a Plus-only account. A store grant still awaiting verification is kept — offline/unverified local truth is trusted until the server says otherwise about that receipt. A user change that lands during a running reconcile is followed by a second pass.

Purchases never go through the sync outbox; they are verified directly.

## Acknowledge policy (Android) and why

Play auto-refunds a purchase that is not acknowledged within **3 days**. snake-classic acknowledges only after the backend verified the purchase, so an unverifiable purchase is refunded — correct when the backend is always up. Jadewell must also work while the purchases endpoint is not deployed (404) or the device is offline, and a $0.99/$2.99 non-consumable refunded under a paying player is the worst outcome. So:

- **Backend reachable** → acknowledge **only after** it returns `verified`. A refusal (`invalid`) is never acknowledged, so Play refunds it — the safe end for a bad receipt.
- **Backend 404 / unreachable / no session** → the purchase stays granted locally and its receipt is queued. Verification is retried on every resume and whenever the session comes online. If it is still unverified **2 days after the purchase time the store reports**, the purchase is acknowledged anyway (one day of margin before Play's deadline). Verification keeps being retried afterwards; a later `refunded`/`invalid` verdict still revokes the entitlement.
- **Trade-off:** acknowledging unverified means a forged/abused receipt could stick if our backend stays unreachable for two days. Play's own signature on the purchase (only Play can deliver a PURCHASED purchase to the listener) and the later server re-check keep that risk small at these prices; the alternative (letting Play refund real purchases while our server is down) is worse.
- **Residual risk:** the deadline is enforced when the app runs (start or resume). A player who buys while the backend is down and doesn't open the app between day 2 and day 3 would be auto-refunded by Play (and keeps no entitlement once the server/queue sees the refund). Acceptable; deploy the endpoint before the product goes live and this never happens.
- **iOS** has no auto-refund: an unverified transaction stays unfinished, and StoreKit replaying it on every launch *is* the retry.

## Backend contract (implemented by the backend; the client is built to exactly this)

All Bearer JWT (the app's backend session).

```
POST /api/v1/purchases/verify
{"platform":"android"|"ios","product_id":"com.pranta.jadewell.remove_ads"|"com.pranta.jadewell.plus",
 "purchase_token":"<android purchaseToken>"|null,
 "transaction_id":"<ios transactionId>"|null,
 "signed_transaction":"<ios JWS>"|null,
 "price_micros":990000|null, "currency":"USD"|null}
→ 200 {"valid":true,"product_id":"…","state":"verified"|"pending"|"refunded"|"invalid","entitlements":{"remove_ads":true,"plus":false}}
→ 4xx {"error":"…"} for a malformed request (422 = unknown product); a purchase bound to another account is 200 pending (or refunded)

POST /api/v1/purchases/restore   {"platform":"…","purchases":[<same item shape>]}  → {"entitlements":{"remove_ads":bool,"plus":bool}}
GET  /api/v1/purchases/entitlements                                              → {"entitlements":{"remove_ads":bool,"plus":bool}}
POST /api/v1/purchases/trial     (no body)                                       → {"entitlements":{…}}
```

Every `entitlements` object also carries `plus_trial_started_at` / `plus_trial_ends_at` (ISO UTC, null = no trial on this account).

`price_micros`/`currency` are the store's price for the product as fetched (left out when unknown); the backend records them for revenue reporting only. A 404 from any of these (backend not deployed yet) is "try later", never a failure.

## Plus trial

A free **3-day** taste of Jadewell Plus, started by the player ("Try Plus free for 3 days" under the
offer cards on the Store screen), **once per account and once per device**. Neither store offers free
trials for one-time products (Play one-time products only have Buy/Rent options and discount offers),
so the clock is ours:

- **Server** (backend `POST /purchases/trial`, docs/PURCHASES.md there): stamps the account's start
  with the server clock; idempotent, never restarts; refused silently for Plus owners.
- **Device** (`lib/state/plus_trial.dart`, SharedPreferences): its own copy, so the trial works offline,
  survives restarts and is never offered twice on the device (not even to a new guest). Starts made
  offline are pushed on the next online session; the server's times always win, and a trial used on
  another device arrives with the account (`GET entitlements`).
- **Perks**: `plusActiveProvider` / `adsOffProvider` = owned **or** trial running; they feed the ad
  service (`setPlus`, `setAdsRemoved`), so every Plus perk works and stops on time (a timer re-emits at
  the end, and every resume checks again because timers stand still while the phone sleeps). `Entitlement.plus` stays ownership only.
- **iOS**: guideline 3.1.1 wants a non-subscription trial to go through a free non-consumable, so the
  button first "buys" the $0 `com.pranta.jadewell.plus_trial` (`PurchaseService.buyPlusTrial`; finished at
  once, never verified, grants nothing itself). The button hides until that product exists in App Store
  Connect. Android starts it directly.
- **End**: the one "Your Plus trial has ended" sheet on the next calm Home visit (`HomePromptQueue`),
  "Keep Plus · price" → Store screen, or "Not now". Never shown again.

## Analytics

`product` is the short id: `remove_ads` or `plus`.

- `iap_view`: `source` (`settings`, `cleared`, `reward_sheet`, `unlock_sheet`, `direct`), `state` (`ready`, `unavailable`, `owned` = Plus already owned); once per opening, when the store has answered.
- `iap_start`, `iap_cancel`, `iap_pending`: `product`.
- `iap_success`: `product`, `verified` (1/0), `value` (double, the store price) and `currency` (ISO code) when known.
- `iap_error`: `code` (e.g. `network_error`, `invalid`, `refunded`, `already_owned`, `restore_failed`), `product` when it concerns one.
- `iap_restore`: `result` (restored / nothing / unavailable / failed).
- `plus_trial_start`: `platform` (`ios` / `android`).
- `plus_trial_end_offer`: `action` (`shown`, `get_plus`, `dismiss`). The Store screen opened from it has `source` `trial_ended`.
- `iap_dismiss`: `source`, `selected` (`plus` / `remove_ads` / `none`): the screen was closed (X, Not now, back) without buying.

No tokens, order ids or account data are logged.

**No GA4 `purchase` event (decision).** Play purchases already reach GA4 as the automatic `in_app_purchase` event (Firebase SDK on Android/iOS, with revenue) once Play is linked to Firebase; logging `purchase` as well would count the same revenue twice. `iap_success` carries `value` + `currency` for funnel work instead. Revisit only if the automatic event turns out to be missing.

## Remaining console steps

### Google Play Console

**Done (Dec 2026):** both products are created and active (one-time, purchase option id `buy`): `com.pranta.jadewell.remove_ads` USD 0.99, `com.pranta.jadewell.plus` USD 2.99. Steps kept for reference:

Production access is **not** required to create the product: in-app products can be created once any app bundle containing Play Billing has been uploaded to *any* track (internal testing is enough). Steps:

1. **Payments profile**: Setup → Payments profile (merchant account) must exist and be verified, or the Monetize section stays locked.
2. **Upload a release AAB** (built from this code; Play Billing adds `com.android.vending.BILLING` automatically) to **Testing → Internal testing** and roll it out.
3. **Monetize with Play → Products → One-time products → Create**:
   - Product ID `com.pranta.jadewell.remove_ads` (cannot be changed or reused later)
   - Name "Remove ads", description "Removes ads between boards. Rewarded videos stay optional."
   - Purchase option id **buy**, non-consumable (one-time); price **USD 0.99**, "Set prices" → update local prices from the USD price
   - **Activate** the product.
   - Repeat for `com.pranta.jadewell.plus`: name "Jadewell Plus", description "No ads between boards, and every extra comes without a video.", purchase option **buy**, **USD 2.99**, activate.
4. **License testers**: Settings → License testing → add the tester Gmail accounts (test purchases are free and auto-refund).
5. **Backend verification access** (for `POST /purchases/verify` on the server):
   - Google Cloud project linked to the Play developer account; enable **Google Play Android Developer API**
   - Create a service account + JSON key; in Play Console → Users and permissions → invite the service-account e-mail with **View financial data** and **Manage orders and subscriptions** for Jadewell
   - Give the JSON key to the backend (its secret store, never this repo). New service accounts can take up to ~24 h before the API accepts them.
   - Optional: Monetization setup → **Real-time developer notifications** → Pub/Sub topic pointing at the backend, so refunds/voided purchases revoke without waiting for the app.
6. **Test**: install from the internal-testing opt-in link on a device signed in with a license tester (a sideloaded debug build signed with another key may load the product but is not a reliable purchase test). Buy → "Verifying…" → celebration; check the order in Order management; Restore after reinstall; refund the test order and confirm the server reports `refunded`.

### App Store Connect

1. **Agreements, Tax and Banking**: the **Paid Apps** agreement must be active (bank + tax forms), or products never load.
2. **App → Monetization → In-App Purchases → +** (twice): type **Non-Consumable**:
   - reference name "Remove ads", Product ID `com.pranta.jadewell.remove_ads`
   - reference name "Jadewell Plus", Product ID `com.pranta.jadewell.plus`
3. **Price schedule**: USD **0.99** (Remove ads) and USD **2.99** (Plus) price points (all territories auto-equalized).
4. **App Store localization** (English): "Remove ads" / "Removes ads between boards. Rewarded videos stay optional."; "Jadewell Plus" / "No ads between boards, and every extra comes without a video."
5. **Review information**: a screenshot of the purchase screen and a note ("One-time purchases; Restore purchase is in the top-right of the purchase screen, Settings → Remove ads & Plus").
6. Status must reach **Ready to Submit**; the first IAP is submitted **with an app version** (add it under the version's "In-App Purchases and Subscriptions" section before submitting the build).
7. **Backend verification**: Users and Access → Integrations → **In-App Purchase** key: create a key (`.p8`), note Key ID and Issuer ID → backend secret store (App Store Server API, used to verify `signed_transaction` / look up `transaction_id`). Optional: App Information → **App Store Server Notifications V2** URL → backend, for refunds/revocations.
8. **Sandbox testers**: Users and Access → Sandbox → add testers; on the device sign in under Settings → App Store → Sandbox Account.
9. **Plus trial product**: one more **Non-Consumable**, reference name "Jadewell Plus 3-day Trial", Product ID
   `com.pranta.jadewell.plus_trial`, price **Free** (tier 0); localization "Jadewell Plus 3-day Trial" / "Try every
   Plus perk free for 3 days. No payment, nothing renews." Review note: "Starts a free, non-renewing 3-day trial of the
   Jadewell Plus one-time purchase (guideline 3.1.1)." Until it exists the app simply doesn't offer the trial on iOS.
10. Xcode side (on the Mac): see `docs/IOS_HANDOFF.md` (In-App Purchase capability; optional StoreKit configuration file for simulator testing).

## Tests

`test/iap/`: entitlement repository (both kinds, plus implies ads removed, merge rules) (memory + Drift: grant / verify / revoke / offline trust / server merge), purchase flow against a fake store and a fake HTTP backend (success → verify → finish; 404 → granted locally, verify later, acknowledge at the 2-day deadline, then verified when the backend ships; no session; pending; cancel; error; already owned → restore; invalid on Android vs iOS; refunded; restore; sign-in merge; stuck spinner on resume; product missing / unavailable / appearing later), Plus purchase/upgrade/restore, pending persistence across restarts, and purchase screen widget states with overflow checks at 360x780, 390x844, 600x1005, text scale 1.0/1.3, light and dark.

## Legal pages (owner to do)

The in-app Terms/Refund/Privacy texts (`assets/legal/`) and the public legal site still describe only Remove ads. Mention Jadewell Plus (one-time, what it includes, refunds through the store) before release.
