import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/progress.dart';
import '../platform/analytics/analytics_service.dart';
import '../platform/display/display_service.dart';
import '../platform/store_listing/store_listing_service.dart';
import 'app_providers.dart';
import 'data_providers.dart';
import 'platform_providers.dart';
import 'update_policy.dart';

// ───────────────────────────── Updates ─────────────────────────────

/// Whether Home runs the session's update check. Off in debug builds: Play
/// only answers for installs it made, so a `flutter run` build learns
/// nothing. Tests override it.
final updateChecksEnabledProvider = Provider<bool>((ref) => !kDebugMode);

/// Result of Settings → App updates.
enum ManualUpdateResult {
  /// Play's update screen opened, or the update is downloading.
  started,

  /// Already on the latest version.
  upToDate,

  /// The player said no in Play's dialog.
  declined,

  /// Play couldn't answer: not a Play install, no Play Store, or offline.
  unavailable,
}

final appUpdateProvider = NotifierProvider<AppUpdateController, UpdateState>(AppUpdateController.new);

/// Play in-app updates (Android), decided by [UpdatePolicy].
///
/// Home runs [checkOnHome] once per session, after its first frame (never
/// during start-up, a board, or on resume; full-screen ads resume the app
/// too). A finished download from an earlier session is installed there and
/// then; an urgent release runs Play's full-screen update; a routine one
/// resolves to [UpdateAction.offer] and Home shows the "Update available"
/// dialog, which calls [acceptOffer] (Play's full-screen update: Play
/// installs and restarts the app by itself) or [snoozeOffer]. Settings →
/// App updates ([checkFromSettings]) checks again whenever the player asks.
///
/// Analytics: `app_update` with `stage` (and `result`), docs/ANALYTICS.md.
class AppUpdateController extends Notifier<UpdateState> {
  /// SharedPreferences (device-only): when the last Later ends.
  static const snoozeUntilKey = 'update.snoozeUntilMs';

  static const checkTimeout = Duration(seconds: 5);

  Future<UpdateAction>? _homeCheck;
  bool _offerPending = false;
  bool _prompted = false;

  StoreListingService get _store => ref.read(storeListingProvider);

  @override
  UpdateState build() => UpdateState.unknown;

  /// An update prompt (the offer, or Play's urgent screen) was put in front
  /// of the player this session: Home's other one-time questions wait.
  bool get promptedThisSession => _prompted;

  /// True from an offer until the player answers it, so a Home that is
  /// rebuilt before it could show the dialog still gets to ask, once.
  bool get offerPending => _offerPending;

  /// The session's check. Every call returns the same future, so a rebuilt
  /// Home never checks twice. Never throws; any failure is [UpdateAction.none].
  Future<UpdateAction> checkOnHome() => _homeCheck ??= _runHomeCheck();

  Future<UpdateAction> _runHomeCheck() async {
    if (!ref.read(updateChecksEnabledProvider) || !_store.supportsUpdates) return UpdateAction.none;
    try {
      final check = await _store.checkForUpdate().timeout(checkTimeout);
      if (!ref.mounted) return UpdateAction.none;
      state = check.state;
      final prefs = ref.read(sharedPreferencesProvider);
      final until = prefs.getInt(snoozeUntilKey);
      final action = UpdatePolicy.decide(
        check,
        snoozedUntil: until == null ? null : DateTime.fromMillisecondsSinceEpoch(until),
        now: DateTime.now(),
      );
      switch (action) {
        case UpdateAction.none:
          break;
        case UpdateAction.offer:
          _offerPending = true;
        case UpdateAction.immediate:
          _prompted = true;
          _log('urgent');
          await _runImmediate();
        case UpdateAction.installDownloaded:
          _log('auto_completed', result: 'home');
          await install();
      }
      return action;
    } catch (e) {
      // Timeout, no Play, offline: never in the way of anything.
      debugPrint('updates: home check failed: $e');
      return UpdateAction.none;
    }
  }

  /// Home's dialog is on screen. Logged here, not at decision time, so
  /// `offered` counts players who actually saw it.
  void markOfferShown() {
    _prompted = true;
    _log('offered');
  }

  /// "Update now": Play's full-screen update. On success Play installs and
  /// restarts, so this usually never returns.
  Future<void> acceptOffer() async {
    _offerPending = false;
    _log('accepted');
    await _runImmediate();
  }

  /// "Later", back, or a tap outside the dialog.
  Future<void> snoozeOffer() async {
    _offerPending = false;
    _log('snoozed');
    await _snooze();
  }

  Future<void> _snooze() async {
    try {
      final until = DateTime.now().add(UpdatePolicy.snooze);
      await ref.read(sharedPreferencesProvider).setInt(snoozeUntilKey, until.millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('updates: snooze not saved: $e');
    }
  }

  /// Backing out of Play's screen counts as Later.
  Future<UpdateFlowResult> _runImmediate() async {
    final r = await _store.startImmediateUpdate();
    _log('immediate_result', result: _flowResult(r));
    if (r == UpdateFlowResult.declined) await _snooze();
    return r;
  }

  /// Settings → App updates: check now and act on the answer.
  Future<ManualUpdateResult> checkFromSettings() async {
    if (!_store.supportsUpdates) {
      _log('manual_check', result: 'unavailable');
      return ManualUpdateResult.unavailable;
    }
    UpdateCheck check;
    try {
      check = await _store.checkForUpdate().timeout(checkTimeout);
    } catch (e) {
      check = UpdateCheck.unknown;
    }
    if (!ref.mounted) return ManualUpdateResult.unavailable;
    state = check.state;
    _log('manual_check', result: switch (check.state) {
      UpdateState.unknown => 'unavailable',
      UpdateState.upToDate => 'up_to_date',
      UpdateState.available => 'available',
      UpdateState.downloading => 'downloading',
      UpdateState.downloaded => 'downloaded',
    });
    switch (check.state) {
      case UpdateState.downloaded:
        await install();
        return ManualUpdateResult.started;
      case UpdateState.downloading:
        return ManualUpdateResult.started;
      case UpdateState.upToDate:
        return ManualUpdateResult.upToDate;
      case UpdateState.unknown:
        return ManualUpdateResult.unavailable;
      case UpdateState.available:
        _offerPending = false;
        // The player asked for it: the full-screen update is the direct path.
        if (check.immediateAllowed) {
          return switch (await _runImmediate()) {
            UpdateFlowResult.accepted => ManualUpdateResult.started,
            UpdateFlowResult.declined => ManualUpdateResult.declined,
            UpdateFlowResult.failed || UpdateFlowResult.error => ManualUpdateResult.unavailable,
          };
        }
        if (check.flexibleAllowed) {
          unawaited(_downloadInBackground());
          return ManualUpdateResult.started;
        }
        return ManualUpdateResult.unavailable;
    }
  }

  /// Restarts into a downloaded update.
  Future<void> install() => _store.completeFlexibleUpdate();

  /// Settings only, when Play allows nothing but the background download.
  /// Settings then shows "Restart to update"; the next Home check installs it.
  Future<void> _downloadInBackground() async {
    state = UpdateState.downloading;
    final r = await _store.startFlexibleUpdate();
    if (!ref.mounted) return;
    state = switch (r) {
      UpdateFlowResult.accepted => UpdateState.downloaded,
      UpdateFlowResult.declined || UpdateFlowResult.failed || UpdateFlowResult.error => UpdateState.available,
    };
  }

  static String _flowResult(UpdateFlowResult r) => switch (r) {
        UpdateFlowResult.accepted => 'success',
        UpdateFlowResult.declined => 'userDeniedUpdate',
        UpdateFlowResult.failed => 'inAppUpdateFailed',
        UpdateFlowResult.error => 'error',
      };

  void _log(String stage, {String? result}) {
    try {
      unawaited(ref.read(analyticsProvider).log(AnalyticsEvents.appUpdate, {
        'stage': stage,
        'result': ?result,
      }));
    } catch (_) {
      // Analytics never breaks an update.
    }
  }
}

// ───────────────────────────── Reviews ─────────────────────────────

/// When the in-app review sheet may appear after a cleared board.
///
/// Play and iOS cap how often the sheet really shows, and never say whether
/// it did, so Jadewell keeps its own, stricter rules: only after a good
/// clear (2+ stars), only once the player has cleared [minClears] boards,
/// at most once every [cooldown], and at most [maxAsks] times ever. Settings
/// → Rate Jadewell is always there for anyone who wants to.
class ReviewPolicy {
  const ReviewPolicy({
    this.minClears = 3,
    this.minStars = 2,
    this.cooldown = const Duration(days: 60),
    this.maxAsks = 4,
  });

  final int minClears;
  final int minStars;
  final Duration cooldown;
  final int maxAsks;

  bool shouldAsk({
    required int boardsCleared,
    required int stars,
    required DateTime now,
    required DateTime? lastAsk,
    required int asks,
  }) =>
      boardsCleared >= minClears &&
      stars >= minStars &&
      asks < maxAsks &&
      (lastAsk == null || now.difference(lastAsk) >= cooldown);
}

final reviewPrompterProvider = Provider<ReviewPrompter>(
  (ref) => ReviewPrompter(
    store: ref.watch(storeListingProvider),
    prefs: () => ref.read(sharedPreferencesProvider),
    // A one-shot repository read: `statsProvider.future` may never resolve
    // when nothing is watching the stream, which silently blocked the review
    // prompt and every cleared-screen offer after it.
    stats: () => ref.read(statsRepositoryProvider).watch().first,
    analytics: ref.watch(analyticsProvider),
  ),
);

class ReviewPrompter {
  ReviewPrompter({
    required this.store,
    required this.prefs,
    required this.stats,
    this.policy = const ReviewPolicy(),
    this.analytics = const NoOpAnalytics(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const _lastAskKey = 'review.lastAskMs';
  static const _asksKey = 'review.asks';

  final StoreListingService store;
  final SharedPreferences Function() prefs;
  final Future<PlayerStats> Function() stats;
  final ReviewPolicy policy;

  /// `review_prompt` (`result: requested`) when the sheet is asked for. The
  /// stores never say whether it showed or what the player did.
  final AnalyticsService analytics;
  final DateTime Function() _clock;
  bool _askedThisSession = false;

  /// The review sheet was requested in this app session (other one-time
  /// questions, like the reminder primer, wait for a later open).
  bool get askedThisSession => _askedThisSession;

  /// After a cleared board with [stars]: shows the review sheet when the
  /// policy allows. True when it asked (so the caller stacks nothing on top).
  Future<bool> maybeAskAfterClear({required int stars}) async {
    // No store to review in (tests, demo mode, iOS until it is listed).
    if (_askedThisSession || !store.canOpenStoreListing) return false;
    final prefs = this.prefs();
    final last = prefs.getInt(_lastAskKey);
    final now = _clock();
    final ok = policy.shouldAsk(
      boardsCleared: (await stats()).boardsCleared,
      stars: stars,
      now: now,
      lastAsk: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last),
      asks: prefs.getInt(_asksKey) ?? 0,
    );
    if (!ok) return false;
    _askedThisSession = true;
    await prefs.setInt(_lastAskKey, now.millisecondsSinceEpoch);
    await prefs.setInt(_asksKey, (prefs.getInt(_asksKey) ?? 0) + 1);
    unawaited(analytics.log(AnalyticsEvents.reviewPrompt, {'result': 'requested'}));
    await store.requestReview();
    return true;
  }
}

// ───────────────────────────── Display ─────────────────────────────

/// The display's rates, for Settings. Re-read with `ref.invalidate`.
final displayRatesProvider = FutureProvider.autoDispose<DisplayRates?>(
  (ref) => ref.watch(displayServiceProvider).read(),
);
