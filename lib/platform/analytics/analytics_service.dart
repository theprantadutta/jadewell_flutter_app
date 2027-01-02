/// Analytics behind an interface (brief §7). Implementations: no-op,
/// debug-print (debug/profile) and Firebase (release only), swapped via
/// `analyticsProvider`. Never put PII in params.
abstract interface class AnalyticsService {
  Future<void> log(String event, [Map<String, Object> params = const {}]);
  Future<void> screen(String name);

  /// Sets (or clears, with null) a user property. Names and values are
  /// sanitised like events (names ≤ 24 chars, values ≤ 36 chars).
  Future<void> setUserProperty(String name, String? value);
}

/// User property names in one place. Each is registered as a user-scoped
/// custom dimension in GA4 (docs/ANALYTICS.md).
abstract final class AnalyticsUserProperties {
  static const account = 'account'; // guest, google, apple, other
  static const adsRemoved = 'ads_removed'; // 0, 1 (Remove ads or Plus)
  static const plus = 'plus'; // 0, 1
  static const onboardingDone = 'onboarding_done'; // 0, 1
  static const theme = 'theme'; // system, light, dark
  static const reminders = 'reminders'; // on, off, blocked
  static const streakBucket = 'streak_bucket'; // 0, 1-2, 3-6, 7-29, 30+
  static const clearsBucket = 'clears_bucket'; // 0, 1-4, 5-19, 20-99, 100+
}

/// Event names in one place so they stay consistent.
abstract final class AnalyticsEvents {
  static const appOpen = 'app_open';
  static const onboardingStep = 'onboarding_step';
  static const onboardingComplete = 'onboarding_complete'; // flow, skipped, step
  static const coachComplete = 'coach_complete'; // layout_id, time_ms: first match on the starter board
  static const howToPlayOpen = 'how_to_play_open'; // source
  static const layoutStart = 'layout_start';
  static const boardCleared = 'board_cleared';
  static const boardAbandon = 'board_abandon';
  static const hintUsed = 'hint_used';
  static const undoUsed = 'undo_used';
  static const shuffleUsed = 'shuffle_used';
  static const deadlockShown = 'deadlock_shown';
  static const dailyStart = 'daily_start';
  static const dailyComplete = 'daily_complete';
  static const starsEarned = 'stars_earned';
  static const layoutUnlockAd = 'layout_unlock_ad';
  static const friendAdded = 'friend_added';
  static const appShared = 'app_shared'; // source
  static const streakRepaired = 'streak_repaired';
  static const settingsChanged = 'settings_changed';
  static const accountLinked = 'account_linked';
  static const secondChance = 'second_chance';

  // Funnels around offers and dead ends (docs/ANALYTICS.md).
  static const rewardOffer = 'reward_offer'; // layout_id?, kind, result (shown / accepted / declined / unavailable / plus)
  static const noMovesChoice = 'no_moves_choice'; // layout_id, choice, source, tiles_left
  static const streakLost = 'streak_lost'; // streak (the length lost)
  static const rateTap = 'rate_tap'; // result (opened / failed)
  static const reviewPrompt = 'review_prompt'; // result (requested): the automatic review sheet after a clear
  static const accountLinkFailed = 'account_link_failed'; // provider, kind (AuthErrorKind), flow (link / sign_in)
  static const signOut = 'sign_out';
  static const accountDeleted = 'account_deleted';

  // Daily-board reminder (local notifications, docs/ANALYTICS.md).
  // `notification_open` is reserved by Firebase, hence `reminder_open`.
  static const reminderPrompt = 'reminder_prompt'; // result (accepted / declined / os_denied), source
  static const reminderScheduled = 'reminder_scheduled'; // hours_ahead, variant
  static const reminderOpen = 'reminder_open'; // day, variant

  /// A server push was tapped. `type`: friend_request, friend_accepted, win_back, announcement.
  static const pushOpen = 'push_open';

  // Remove ads and Plus (IAP, docs/IAP.md). `product` is `remove_ads` / `plus`;
  // iap_error carries a short `code`; no tokens or ids.
  static const iapView = 'iap_view'; // source, state (ready / unavailable / owned)
  static const iapStart = 'iap_start'; // product
  static const iapSuccess = 'iap_success'; // product, verified, value, currency
  static const iapCancel = 'iap_cancel'; // product
  static const iapPending = 'iap_pending'; // product
  static const iapDismiss = 'iap_dismiss'; // source, selected: the Store screen closed without buying
  static const iapRestore = 'iap_restore';
  static const iapError = 'iap_error'; // code, product
  static const plusTrialStart = 'plus_trial_start'; // platform (ios / android)
  static const plusTrialEndOffer = 'plus_trial_end_offer'; // action: shown / get_plus / dismiss

  // Ads (docs/ADS.md). `ad_reward` is reserved by Firebase, hence the prefix.
  static const adGate = 'ad_gate'; // trigger, reason: every gate decision
  static const adShown = 'ad_shown'; // format, placement, reason
  static const adReward = 'jw_ad_reward'; // placement, format
  static const adLoadFailed = 'ad_load_failed'; // format, code, message, attempt
  static const adRevenue = 'ad_revenue'; // format, placement, ad_source, value_micros, currency, precision
  static const adLoadStats = 'ad_load_stats'; // format, requested, filled, failed

  // In-app updates (Play, Android). One event, docs/ANALYTICS.md.
  static const appUpdate = 'app_update'; // stage, result

  // Settings → More games (docs/CROSS_PROMO.md). One event, by `stage`.
  static const moreGames = 'more_games'; // stage (opened / shown / tapped / open_failed), source, game

  // Ad safety (docs/ADS.md, docs/ANALYTICS.md).
  static const adShowFailed = 'ad_show_failed'; // format, placement, code
  static const adUnavailable = 'ad_unavailable'; // placement, reason (not_loaded / not_ready / capped / consent)
  static const adDismissedNoReward = 'ad_dismissed_no_reward'; // placement, format
  static const adConsent = 'ad_consent'; // can_request (0/1), status; once per session
}

class NoOpAnalytics implements AnalyticsService {
  const NoOpAnalytics();
  @override
  Future<void> log(String event, [Map<String, Object> params = const {}]) async {}
  @override
  Future<void> screen(String name) async {}
  @override
  Future<void> setUserProperty(String name, String? value) async {}
}
