import 'dart:async';
import 'dart:math' as math;

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../analytics/analytics_service.dart';
import 'ad_activity.dart';
import 'ad_config.dart';
import 'ad_gate.dart';
import 'ad_service.dart';

/// The interstitial is decided the moment a board clears but shown this much
/// later, so it lands on the cleared screen (the game hands over ~1.3 s after
/// the last match) and never over the board's final animation. A player who
/// moves on to the next board first cancels it ([onBoardStarted]).
const kInterstitialDelay = Duration(milliseconds: 1600);

/// Whether an ad failed to load because there is no connection. The SDKs
/// document code 2 for that, but Android answers 0 (internal error) with
/// "Unable to resolve host" when the device is offline.
@visibleForTesting
bool isOfflineLoadError(int code, String message) =>
    code == 2 ||
    message.contains('Unable to resolve host') ||
    message.contains('Error while connecting to ad server') ||
    message.contains('Internet connection appears to be offline');

/// AdMob (docs/ADS.md). Consent first (UMP, then ATT on iOS), fail closed on
/// `canRequestAds()`, then the SDK and staggered preloads with retry backoff.
/// The automatic formats go through the pure [AdGate]; opt-in rewarded ads
/// resolve true only from the SDK's reward callback.
class AdServiceImpl implements AdService {
  AdServiceImpl({
    required this._store,
    required this._analytics,
    this.rules = const AdGateRules(),
    int Function()? clock,
    AdActivity? activity,
  }) : _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch),
       _activity = activity ?? AdActivity.instance {
    _activity.addListener(_onActivity);
  }

  final AdActivity _activity;
  final AdGateStore _store;
  final AnalyticsService _analytics;
  final int Function() _clock;
  final AdGateRules rules;

  // ---- tunables ----
  static const _consentTimeout = Duration(seconds: 10);
  static const _onDemandWait = Duration(seconds: 5); // a tapped "watch" button waits this long for a fill

  /// UMP's request error for "no connection" (FormError.INTERNET_ERROR /
  /// UMPRequestErrorCodeNetwork).
  static int get _consentNetworkError => defaultTargetPlatform == TargetPlatform.iOS ? 3 : 2;
  static const _rewardGrace = Duration(milliseconds: 1000); // earn event arriving after dismiss
  static const _preloadStagger = Duration(milliseconds: 1500);
  static const _boardSettle = Duration(seconds: 4); // the deal animation, before a board's loads
  static const _loadLost = Duration(seconds: 60); // no answer by then: the SDK dropped the request
  static const _retryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 10),
    Duration(seconds: 45),
    Duration(minutes: 3),
    Duration(minutes: 10),
  ];
  static const _expiry = {
    AdFormat.interstitial: Duration(hours: 1),
    AdFormat.rewarded: Duration(hours: 1),
    AdFormat.rewardedInterstitial: Duration(hours: 1),
    AdFormat.appOpen: Duration(hours: 4),
  };

  // Debug-only consent testing (never applied in release):
  //   --dart-define=ADS_DEBUG_GEOGRAPHY=eea --dart-define=ADS_TEST_DEVICE_ID=<hashed id from logcat>
  static const _debugGeography = String.fromEnvironment('ADS_DEBUG_GEOGRAPHY');
  static const _debugDeviceId = String.fromEnvironment('ADS_TEST_DEVICE_ID');

  // ---- state ----
  bool _initStarted = false;
  final Completer<void> _initDone = Completer<void>();
  bool _sdkReady = false;
  Future<void>? _sdkStarting;
  bool _canRequestAds = false;
  bool _consentUpdated = false;
  Future<void>? _consentUpdating;

  /// The last consent status request failed for lack of a connection.
  bool _consentOffline = false;
  bool _privacyOptionsRequired = false;
  bool _adsRemoved = false;
  bool _plus = false;

  AdGateCounters _counters = const AdGateCounters();
  bool _countersLoaded = false;

  final Map<AdFormat, AdWithoutView> _held = {};
  final Map<AdFormat, int> _loadedAtMs = {};

  /// When each running load was asked for. The SDK may never answer (seen for
  /// requests caught by the app going to the background), so one older than
  /// [_loadLost] no longer blocks the next.
  final Map<AdFormat, int> _loading = {};
  final Map<AdFormat, String> _placements = {};
  final Map<AdFormat, _LoadCount> _loadCounts = {};
  final Map<AdFormat, int> _attempts = {};

  /// Formats whose last load failed for lack of a connection.
  final Set<AdFormat> _networkFailed = {};
  final Map<AdFormat, Timer> _retryTimers = {};
  final List<Timer> _staggerTimers = [];
  final List<Timer> _boardTimers = [];

  /// Retries that came due in the background, for the next resume.
  final Set<AdFormat> _retryOnResume = {};
  final StreamController<void> _changed = StreamController<void>.broadcast();
  final math.Random _random = math.Random();

  bool _fullScreenShowing = false;
  Timer? _pendingInterstitial;
  Timer? _imminentInterstitial;
  bool _boardActive = false;
  bool _boardOnScreen = false;

  /// Opt-in rewarded hints + shuffles shown since the last [onBoardStarted].
  int _rewardedThisBoard = 0;
  bool _consentLogged = false;

  AppLifecycleListener? _lifecycle;
  int? _backgroundedAtMs;
  int? _lastAppOpenMs;
  bool _suppressNextAppOpen = false;

  static bool get _supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// A board is in progress or on screen: no app open ad, no consent form.
  bool get _onBoard => _boardActive || _activity.boardOnScreen;

  /// The game screen went away: whatever board was active is over (left,
  /// abandoned or cleared), so `_boardActive` must not outlive it.
  void _onActivity() {
    final on = _activity.boardOnScreen;
    if (on == _boardOnScreen) return;
    _boardOnScreen = on;
    if (!on) _boardActive = false;
  }

  /// SDK started and consent allows ad requests.
  bool get _adsEnabled => _sdkReady && _canRequestAds;

  /// Interstitial and app open.
  bool get _automaticOn => _adsEnabled && !_adsRemoved;

  bool get _foreground {
    final s = WidgetsBinding.instance.lifecycleState;
    return s == null || s == AppLifecycleState.resumed;
  }

  // ================================================================ AdService

  @override
  bool get adsRemoved => _adsRemoved;

  @override
  void setAdsRemoved(bool removed) {
    if (removed == _adsRemoved) return;
    _adsRemoved = removed;
    if (removed) {
      _cancelPendingInterstitial();
      for (final f in const [AdFormat.interstitial, AdFormat.appOpen]) {
        _retryTimers.remove(f)?.cancel();
        _drop(f);
      }
    } else {
      _preloadAll();
    }
  }

  @override
  bool get plus => _plus;

  @override
  void setPlus(bool plus) => _plus = plus;

  /// Plus: the reward without an ad. Hints + shuffles keep the per-board
  /// cap (the board plays exactly as hard as with videos); nothing counts
  /// toward the daily ad cap, and no ad event is logged (callers log the
  /// reward with `plus`).
  RewardResult _grantPlus(String placement, {required bool boardScoped}) {
    if (boardScoped && _rewardedThisBoard >= rules.rewardedPerBoard) {
      _log(AnalyticsEvents.adGate, {
        'trigger': 'opt_in',
        'reason': AdGateReason.cap,
        'scope': 'board',
        'placement': placement,
        'plus': 1,
      });
      return RewardResult.boardLimit;
    }
    if (boardScoped) _rewardedThisBoard++;
    return RewardResult.earned;
  }

  @override
  bool get privacyOptionsRequired => _privacyOptionsRequired;

  @override
  Future<bool> showPrivacyOptions() async {
    if (!_supported) return false;
    _suppressNextAppOpen = true;
    final done = Completer<bool>();
    try {
      await ConsentForm.showPrivacyOptionsForm((FormError? error) {
        if (error != null) debugPrint('ads: privacy options form failed: ${error.message}');
        if (!done.isCompleted) done.complete(error == null);
      });
    } catch (e) {
      debugPrint('ads: privacy options form threw: $e');
      if (!done.isCompleted) done.complete(false);
    }
    final shown = await done.future;
    if (!shown) _suppressNextAppOpen = false;
    await _onConsentChanged();
    return shown;
  }

  @override
  Future<void> init() async {
    if (_initStarted) return _initDone.future;
    _initStarted = true;
    try {
      _ensureCounters();
      if (!_supported) return;
      _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
      await _updateConsent();
      await _requestTracking();
      await _refreshCanRequestAds();
      if (_canRequestAds) await _startSdk();
      await _logConsent();
      debugPrint('ads: init done (canRequestAds=$_canRequestAds, sdk=$_sdkReady)');
    } catch (e, st) {
      debugPrint('ads: init failed: $e\n$st');
    } finally {
      if (!_initDone.isCompleted) _initDone.complete();
      _notify();
    }
  }

  @override
  bool isRewardedReady(RewardedPlacement placement) =>
      _plus || _adsEnabled && _formatsFor(placement).any((f) => _fresh(f) != null);

  /// Hints and shuffles come up in the middle of a board, so they use the
  /// short format, and a full video when no short ad is there; the bigger
  /// rewards always use a full rewarded video.
  static List<AdFormat> _formatsFor(RewardedPlacement placement) => switch (placement) {
    RewardedPlacement.hint || RewardedPlacement.shuffle => const [AdFormat.rewardedInterstitial, AdFormat.rewarded],
    RewardedPlacement.unlockLayout || RewardedPlacement.streakRepair => const [AdFormat.rewarded],
  };

  @override
  RewardResult? get boardHelpLimit {
    if (_plus) return _rewardedThisBoard >= rules.rewardedPerBoard ? RewardResult.boardLimit : null;
    return _limit(boardScoped: true);
  }

  @override
  Future<RewardResult> showRewarded(RewardedPlacement placement) async {
    final name = _snake(placement.name);
    final boardScoped = placement == RewardedPlacement.hint || placement == RewardedPlacement.shuffle;
    if (_plus) return _grantPlus(name, boardScoped: boardScoped);
    final limit = _capped(name, boardScoped: boardScoped);
    if (limit != null) return limit;
    if (!await _readyForOnDemand()) {
      _logUnavailable(name, _notReadyReason());
      return _notReady();
    }
    final formats = _formatsFor(placement);
    final ad = await _takeOrWait(formats);
    if (ad is RewardedInterstitialAd) {
      return _presentRewarded<RewardedInterstitialAd>(
        boardScoped: boardScoped,
        ad: ad,
        format: AdFormat.rewardedInterstitial,
        placement: name,
        reason: 'opt_in',
        attach: (cb) => ad.fullScreenContentCallback = cb,
        show: (onEarned) => ad.show(onUserEarnedReward: onEarned),
      );
    }
    if (ad is! RewardedAd) {
      _logUnavailable(name, 'not_loaded');
      return _notLoaded(formats);
    }
    return _presentRewarded<RewardedAd>(
      boardScoped: boardScoped,
      ad: ad,
      format: AdFormat.rewarded,
      placement: name,
      reason: 'opt_in',
      attach: (cb) => ad.fullScreenContentCallback = cb,
      show: (onEarned) => ad.show(onUserEarnedReward: onEarned),
    );
  }

  @override
  Future<RewardResult> showRewardedInterstitial(RewardedInterstitialPlacement placement) async {
    final name = _snake(placement.name);
    if (_plus) return _grantPlus(name, boardScoped: false);
    final limit = _capped(name, boardScoped: false);
    if (limit != null) return limit;
    if (!await _readyForOnDemand()) {
      _logUnavailable(name, _notReadyReason());
      return _notReady();
    }
    // The player accepted the intro sheet: a rewarded video is an equally
    // fair way to deliver the same reward when no rewarded interstitial filled.
    const formats = [AdFormat.rewardedInterstitial, AdFormat.rewarded];
    final ad = await _takeOrWait(formats);
    if (ad is RewardedInterstitialAd) {
      return _presentRewarded<RewardedInterstitialAd>(
        ad: ad,
        format: AdFormat.rewardedInterstitial,
        placement: name,
        reason: 'opt_in',
        attach: (cb) => ad.fullScreenContentCallback = cb,
        show: (onEarned) => ad.show(onUserEarnedReward: onEarned),
      );
    }
    if (ad is RewardedAd) {
      return _presentRewarded<RewardedAd>(
        ad: ad,
        format: AdFormat.rewarded,
        placement: name,
        reason: 'opt_in',
        attach: (cb) => ad.fullScreenContentCallback = cb,
        show: (onEarned) => ad.show(onUserEarnedReward: onEarned),
      );
    }
    _logUnavailable(name, 'not_loaded');
    return _notLoaded(formats);
  }

  @override
  void onBoardStarted() {
    _boardActive = true;
    _rewardedThisBoard = 0; // a new board attempt (fresh, resumed or restarted)
    if (_pendingInterstitial != null) {
      _cancelPendingInterstitial();
      _logGate(AdTrigger.boardCleared, AdGateReason.boardStarted);
    }
    // Warm the formats this board may need, once its tiles have landed (a load
    // costs frames) and not before a retry that is already due.
    for (final t in _boardTimers) {
      t.cancel();
    }
    _boardTimers.clear();
    void warm(int step, AdFormat f, void Function() load) => _boardTimers.add(
      Timer(_boardSettle + _preloadStagger * step, () {
        if (!_retryTimers.containsKey(f)) load();
      }),
    );
    warm(0, AdFormat.rewardedInterstitial, () => _load(AdFormat.rewardedInterstitial));
    warm(1, AdFormat.rewarded, () => _load(AdFormat.rewarded));
    warm(2, AdFormat.interstitial, _maybeLoadInterstitial);
  }

  @override
  Future<bool> onBoardCleared({required bool isDaily}) async {
    _boardActive = false;
    _ensureCounters();
    _counters = _counters.boardCompleted();
    _save();
    final decision = AdGate.evaluate(
      AdGateContext(
        trigger: AdTrigger.boardCleared,
        nowMs: _clock(),
        counters: _counters,
        adsRemoved: _adsRemoved,
        adsEnabled: _adsEnabled,
        hasUnit: AdConfig.hasUnit(AdFormat.interstitial),
        loaded: _fresh(AdFormat.interstitial) != null,
        fullScreenShowing: _fullScreenShowing,
        foreground: _foreground,
        isDaily: isDaily,
        rules: rules,
      ),
    );
    _logGate(AdTrigger.boardCleared, decision.reason, daily: isDaily);
    if (decision.format == null) {
      _maybeLoadInterstitial();
      return false;
    }
    _cancelPendingInterstitial();
    // Taps on the cleared screen are held from kAdTapGuard before the ad
    // until it is on screen (AdTapGuard), so none lands on the ad.
    _activity.pending();
    _imminentInterstitial = Timer(kInterstitialDelay - kAdTapGuard, () {
      _imminentInterstitial = null;
      _activity.imminent();
    });
    _pendingInterstitial = Timer(kInterstitialDelay, () {
      _pendingInterstitial = null;
      unawaited(_showInterstitial(isDaily: isDaily, reason: decision.reason));
    });
    return true;
  }

  // ============================================================ consent + SDK

  /// UMP consent status, showing the form when required. Only the status
  /// request is time-limited (a player reading the form is not a hang); an
  /// answer arriving after the deadline still applies via [_onConsentChanged].
  /// On timeout/failure `canRequestAds()` falls back to the cached status.
  ///
  /// [showForm] false (a board is on screen): only the status is refreshed; a
  /// required form waits for the next resume off the board.
  Future<void> _updateConsent({bool showForm = true, Duration timeout = _consentTimeout}) => _consentUpdating ??=
      _updateConsentUnguarded(showForm: showForm, timeout: timeout).whenComplete(() => _consentUpdating = null);

  Future<void> _updateConsentUnguarded({required bool showForm, required Duration timeout}) async {
    try {
      final answered = Completer<void>();
      final finished = Completer<void>();
      var timedOut = false;
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(consentDebugSettings: _debugConsentSettings()),
        () async {
          if (!answered.isCompleted) answered.complete();
          _consentOffline = false;
          if (showForm) {
            try {
              await ConsentForm.loadAndShowConsentFormIfRequired((FormError? error) {
                if (error != null) debugPrint('ads: consent form: ${error.message}');
              });
            } catch (e) {
              debugPrint('ads: consent form threw: $e');
            }
            _consentUpdated = true;
          }
          if (!finished.isCompleted) finished.complete();
          if (timedOut) unawaited(_onConsentChanged());
        },
        (FormError error) {
          debugPrint('ads: consent update failed: ${error.message}');
          _consentOffline = error.errorCode == _consentNetworkError;
          if (!answered.isCompleted) answered.complete();
          if (!finished.isCompleted) finished.complete();
        },
      );
      await answered.future.timeout(
        timeout,
        onTimeout: () {
          timedOut = true;
          debugPrint('ads: consent update timed out; using the cached status');
          if (!finished.isCompleted) finished.complete();
        },
      );
      await finished.future;
      await _refreshPrivacyOptions();
    } catch (e) {
      debugPrint('ads: consent errored: $e');
    }
  }

  ConsentDebugSettings? _debugConsentSettings() {
    if (kReleaseMode || (_debugGeography.isEmpty && _debugDeviceId.isEmpty)) return null;
    return ConsentDebugSettings(
      debugGeography: switch (_debugGeography) {
        'eea' => DebugGeography.debugGeographyEea,
        'us' => DebugGeography.debugGeographyRegulatedUsState,
        _ => null,
      },
      testIdentifiers: _debugDeviceId.isEmpty ? null : [_debugDeviceId],
    );
  }

  Future<void> _refreshPrivacyOptions() async {
    try {
      final status = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus();
      _privacyOptionsRequired = status == PrivacyOptionsRequirementStatus.required;
    } catch (_) {
      _privacyOptionsRequired = false;
    }
  }

  /// iOS App Tracking Transparency, asked once (after the UMP form, which may
  /// already have asked it through its IDFA explainer).
  Future<void> _requestTracking() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      final status = await AppTrackingTransparency.trackingAuthorizationStatus;
      if (status == TrackingStatus.notDetermined) {
        _suppressNextAppOpen = true;
        await AppTrackingTransparency.requestTrackingAuthorization();
      }
    } catch (e) {
      debugPrint('ads: ATT request failed: $e');
    }
  }

  /// `ad_consent`, once per session: whether ads may be requested and the
  /// UMP status behind it.
  Future<void> _logConsent() async {
    if (_consentLogged) return;
    _consentLogged = true;
    var status = 'unknown';
    try {
      status = _snake((await ConsentInformation.instance.getConsentStatus()).name);
    } catch (_) {
      status = 'error';
    }
    _log(AnalyticsEvents.adConsent, {'can_request': _canRequestAds ? 1 : 0, 'status': status});
  }

  /// Fail closed: a platform error means no ad requests this session.
  Future<void> _refreshCanRequestAds() async {
    try {
      _canRequestAds = await ConsentInformation.instance.canRequestAds();
    } catch (e) {
      debugPrint('ads: canRequestAds failed, ads off: $e');
      _canRequestAds = false;
    }
  }

  /// Consent was settled late, or changed in the privacy options form.
  Future<void> _onConsentChanged() async {
    await _refreshCanRequestAds();
    await _refreshPrivacyOptions();
    if (_canRequestAds) {
      if (_sdkReady) {
        _rearm();
      } else {
        await _startSdk();
      }
    } else {
      _cancelPendingInterstitial();
      for (final f in AdFormat.values) {
        _retryTimers.remove(f)?.cancel();
        _drop(f);
      }
    }
    _notify();
  }

  Future<void> _startSdk() => _sdkStarting ??= () async {
    try {
      await MobileAds.instance.updateRequestConfiguration(
        RequestConfiguration(
          // A calm family-friendly puzzle game: PG ceiling. Child-directed
          // treatment stays unspecified (the app is not directed at children).
          maxAdContentRating: MaxAdContentRating.pg,
          testDeviceIds: (!kReleaseMode && _debugDeviceId.isNotEmpty) ? [_debugDeviceId] : null,
        ),
      );
      await MobileAds.instance.initialize();
      _sdkReady = true;
      _preloadAll();
    } catch (e) {
      debugPrint('ads: SDK start failed: $e');
      _sdkStarting = null;
    }
  }();

  Future<bool> _readyForOnDemand() async {
    if (!_supported) return false;
    if (!_initStarted) unawaited(init());
    if (!_initDone.isCompleted) {
      await _initDone.future.timeout(_onDemandWait, onTimeout: () {});
    } else if (!_consentUpdated && !_adsEnabled) {
      // This session started without a connection, so consent was never
      // answered: a tapped offer is a good reason to ask again.
      await _updateConsent(showForm: !_onBoard, timeout: _onDemandWait);
      await _onConsentChanged();
    }
    return _adsEnabled && !_fullScreenShowing;
  }

  // ================================================================== loading

  /// Requests every format the app may need soon, one at a time (requesting
  /// all at once exhausts the WebView JS engines), opt-in rewarded first.
  /// App open is not here: it is requested on resume, for the next return.
  void _preloadAll() {
    for (final t in _staggerTimers) {
      t.cancel();
    }
    _staggerTimers.clear();
    final steps = <void Function()>[
      () => _load(AdFormat.rewardedInterstitial),
      () => _load(AdFormat.rewarded),
      _maybeLoadInterstitial,
    ];
    for (var i = 0; i < steps.length; i++) {
      _staggerTimers.add(Timer(_preloadStagger * i, steps[i]));
    }
  }

  /// Network back, consent granted: forget exhausted backoffs and reload.
  void _rearm() {
    _attempts.clear();
    for (final t in _retryTimers.values) {
      t.cancel();
    }
    _retryTimers.clear();
    _preloadAll();
  }

  /// The interstitial is only worth holding when the next clear could show it.
  void _maybeLoadInterstitial() {
    _ensureCounters();
    final next = _counters.boardCompleted();
    if (next.completedBoards <= rules.freeBoards) return;
    if (next.boardsSinceInterstitial < rules.boardsPerInterstitial) return;
    _load(AdFormat.interstitial);
  }

  bool _wanted(AdFormat f) => switch (f) {
    AdFormat.rewarded || AdFormat.rewardedInterstitial => _adsEnabled,
    _ => _automaticOn,
  };

  /// The held ad for [f] if it has not expired (an expired one is dropped).
  AdWithoutView? _fresh(AdFormat f) {
    final ad = _held[f];
    if (ad == null) return null;
    final age = _clock() - (_loadedAtMs[f] ?? 0);
    if (age >= 0 && age < _expiry[f]!.inMilliseconds) return ad;
    _drop(f);
    return null;
  }

  void _drop(AdFormat f) {
    final ad = _held.remove(f);
    _loadedAtMs.remove(f);
    unawaited(ad?.dispose());
  }

  void _load(AdFormat f, {bool force = false}) {
    if (!_adsEnabled || (!force && !_wanted(f))) return;
    if (_fresh(f) != null) return;
    final started = _clock();
    final running = _loading[f];
    if (running != null && started - running < _loadLost.inMilliseconds) return;
    final unit = AdConfig.unitId(f);
    if (unit.isEmpty) return;
    _loading[f] = started;
    final count = _loadCounts.putIfAbsent(f, _LoadCount.new);
    count.requested++;
    const request = AdRequest();

    void loaded(AdWithoutView ad) {
      count.filled++;
      if (_loading[f] == started) _loading.remove(f);
      if (_held.containsKey(f)) {
        unawaited(ad.dispose()); // a late answer; the load that replaced it was faster
        return;
      }
      ad.onPaidEvent = (paid, valueMicros, precision, currencyCode) => _log(AnalyticsEvents.adRevenue, {
        'format': f.key,
        'placement': _placements[f] ?? 'unknown',
        'ad_source': paid.responseInfo?.loadedAdapterResponseInfo?.adSourceName ?? 'unknown',
        'value_micros': valueMicros.round(),
        'currency': currencyCode,
        'precision': precision.name,
      });
      _networkFailed.remove(f);
      _held[f] = ad;
      _loadedAtMs[f] = _clock();
      _attempts[f] = 0;
      _retryTimers.remove(f)?.cancel();
      _notify();
    }

    void failed(LoadAdError e) {
      count.failed++;
      if (_loading[f] != started) return; // given up on already
      _loading.remove(f);
      isOfflineLoadError(e.code, e.message) ? _networkFailed.add(f) : _networkFailed.remove(f);
      debugPrint('ads: ${f.key} failed to load (${e.code}): ${e.message}');
      _log(AnalyticsEvents.adLoadFailed, {
        'format': f.key,
        'code': e.code,
        'message': e.message,
        'attempt': (_attempts[f] ?? 0) + 1,
      });
      _scheduleRetry(f);
      _notify();
    }

    try {
      switch (f) {
        case AdFormat.interstitial:
          unawaited(
            InterstitialAd.load(
              adUnitId: unit,
              request: request,
              adLoadCallback: InterstitialAdLoadCallback(onAdLoaded: loaded, onAdFailedToLoad: failed),
            ),
          );
        case AdFormat.rewarded:
          unawaited(
            RewardedAd.load(
              adUnitId: unit,
              request: request,
              rewardedAdLoadCallback: RewardedAdLoadCallback(onAdLoaded: loaded, onAdFailedToLoad: failed),
            ),
          );
        case AdFormat.rewardedInterstitial:
          unawaited(
            RewardedInterstitialAd.load(
              adUnitId: unit,
              request: request,
              rewardedInterstitialAdLoadCallback: RewardedInterstitialAdLoadCallback(
                onAdLoaded: loaded,
                onAdFailedToLoad: failed,
              ),
            ),
          );
        case AdFormat.appOpen:
          unawaited(
            AppOpenAd.load(
              adUnitId: unit,
              request: request,
              adLoadCallback: AppOpenAdLoadCallback(onAdLoaded: loaded, onAdFailedToLoad: failed),
            ),
          );
      }
    } catch (e) {
      _loading.remove(f);
      debugPrint('ads: ${f.key} load threw: $e');
      _scheduleRetry(f);
    }
  }

  /// Backoff with jitter (formats that failed together must not retry on
  /// the same tick). No-fill is routine without mediation; the long tail
  /// lets fill recover later in the session.
  void _scheduleRetry(AdFormat f) {
    if (!_wanted(f)) return;
    final attempt = _attempts[f] ?? 0;
    if (attempt >= _retryDelays.length) return;
    _attempts[f] = attempt + 1;
    _retryTimers.remove(f)?.cancel();
    final d = _retryDelays[attempt] * (0.8 + _random.nextDouble() * 0.6);
    _retryTimers[f] = Timer(d, () {
      _retryTimers.remove(f);
      _foreground ? _load(f) : _retryOnResume.add(f);
    });
  }

  /// The first held ad of [formats], in that order, or whichever loads first
  /// within [_onDemandWait]; removed from the pool (the caller shows it).
  Future<AdWithoutView?> _takeOrWait(List<AdFormat> formats) async {
    bool ready() => formats.any((f) => _fresh(f) != null);
    if (!ready()) {
      for (final f in formats) {
        _attempts[f] = 0; // a tap is a good reason to try now
        _retryTimers.remove(f)?.cancel();
        _networkFailed.remove(f);
        _load(f, force: true);
      }
      await _waitFor(ready, giveUp: () => _networkFailed.containsAll(formats));
    }
    for (final f in formats) {
      final ad = _fresh(f);
      if (ad == null) continue;
      _held.remove(f);
      return ad;
    }
    return null;
  }

  /// [giveUp]: waiting longer cannot help (offline), so answer at once.
  Future<void> _waitFor(bool Function() ready, {bool Function()? giveUp}) async {
    if (ready()) return;
    final done = Completer<void>();
    final sub = _changed.stream.listen((_) {
      if (!done.isCompleted && (ready() || !_adsEnabled || (giveUp?.call() ?? false))) done.complete();
    });
    try {
      await done.future.timeout(_onDemandWait, onTimeout: () {});
    } finally {
      await sub.cancel();
    }
  }

  // ================================================================== showing

  Future<void> _showInterstitial({required bool isDaily, required String reason}) async {
    final ad = _fresh(AdFormat.interstitial);
    if (ad is! InterstitialAd || !_foreground || _fullScreenShowing || !_automaticOn) {
      _activity.cancelled();
      _logGate(AdTrigger.boardCleared, AdGateReason.showFailed, daily: isDaily);
      _maybeLoadInterstitial();
      return;
    }
    _held.remove(AdFormat.interstitial);
    final shown = await _present<InterstitialAd>(
      ad: ad,
      format: AdFormat.interstitial,
      placement: isDaily ? 'daily_cleared' : 'board_cleared',
      reason: reason,
      attach: (cb) => ad.fullScreenContentCallback = cb,
      show: (_) => ad.show(),
    );
    if (!shown) _logGate(AdTrigger.boardCleared, AdGateReason.showFailed, daily: isDaily);
  }

  /// Why ads are not running, for the player.
  RewardResult _notReady() => !_adsEnabled && _consentOffline ? RewardResult.offline : RewardResult.unavailable;

  /// Why nothing loaded, for the player.
  RewardResult _notLoaded(List<AdFormat> formats) =>
      formats.any(_networkFailed.contains) ? RewardResult.offline : RewardResult.unavailable;

  /// [_present] for a rewarded format, with the reason when it paid nothing.
  Future<RewardResult> _presentRewarded<T extends AdWithoutView>({
    required T ad,
    required AdFormat format,
    required String placement,
    required String reason,
    required void Function(FullScreenContentCallback<T> callback) attach,
    required Future<void> Function(OnUserEarnedRewardCallback onEarned) show,
    bool boardScoped = false,
  }) async {
    var opened = false;
    final earned = await _present<T>(
      ad: ad,
      format: format,
      placement: placement,
      reason: reason,
      attach: attach,
      show: show,
      rewarded: true,
      boardScoped: boardScoped,
      onShown: () => opened = true,
    );
    if (earned) return RewardResult.earned;
    return opened ? RewardResult.closedEarly : RewardResult.unavailable;
  }

  /// Shows [ad] and completes once it is gone. For [rewarded] formats the
  /// result is whether the SDK's reward callback fired (granted once; an earn
  /// event that lands after the dismiss is honoured within [_rewardGrace]).
  /// Otherwise, whether the ad was shown.
  Future<bool> _present<T extends AdWithoutView>({
    required T ad,
    required AdFormat format,
    required String placement,
    required String reason,
    required void Function(FullScreenContentCallback<T> callback) attach,
    required Future<void> Function(OnUserEarnedRewardCallback onEarned) show,
    bool rewarded = false,
    bool boardScoped = false,
    void Function()? onShown,
  }) async {
    final done = Completer<bool>();
    var shown = false;
    var earned = false;
    var dismissed = false;

    void finish(bool value) {
      if (!done.isCompleted) done.complete(value);
    }

    void earn() {
      if (earned) return;
      earned = true;
      _log(AnalyticsEvents.adReward, {'placement': placement, 'format': format.key});
      if (dismissed) finish(true);
    }

    void gone(T ad) {
      _fullScreenShowing = false;
      // Taps on the screen underneath stay held for kAdTapGuard after an ad
      // that was on screen; one that never showed releases them at once.
      shown ? _activity.dismissed() : _activity.cancelled();
      if (shown) {
        _counters = _counters.fullScreenShown(_clock()); // gaps count from the end of the ad
        _save();
      }
      unawaited(ad.dispose());
      if (format != AdFormat.appOpen) {
        _load(format); // next one; app open is requested on the next resume
      }
    }

    attach(
      FullScreenContentCallback<T>(
        onAdShowedFullScreenContent: (_) {
          shown = true;
          onShown?.call();
          final now = _clock();
          _counters = switch (format) {
            AdFormat.interstitial => _counters.interstitialShown(now),
            _ when rewarded => _counters.rewardedShown(now),
            _ => _counters.fullScreenShown(now),
          };
          if (boardScoped) _rewardedThisBoard++;
          if (format == AdFormat.appOpen) _lastAppOpenMs = now;
          _save();
          _log(AnalyticsEvents.adShown, {'format': format.key, 'placement': placement, 'reason': reason});
        },
        onAdDismissedFullScreenContent: (ad) {
          dismissed = true;
          gone(ad);
          if (!rewarded || earned) {
            finish(true);
          } else {
            Timer(_rewardGrace, () {
              if (!earned) _log(AnalyticsEvents.adDismissedNoReward, {'placement': placement, 'format': format.key});
              finish(earned);
            });
          }
        },
        onAdFailedToShowFullScreenContent: (ad, error) {
          debugPrint('ads: ${format.key} failed to show (${error.code}): ${error.message}');
          _logShowFailed(format, placement, error.code);
          gone(ad);
          finish(rewarded ? earned : shown);
        },
      ),
    );

    _placements[format] = placement;
    _fullScreenShowing = true;
    _activity.showing();
    try {
      await show((_, _) => earn());
    } catch (e) {
      // show() is a platform call; if it throws, no callback ever arrives.
      debugPrint('ads: ${format.key} show() threw: $e');
      _logShowFailed(format, placement, -1);
      _fullScreenShowing = false;
      _activity.cancelled();
      unawaited(ad.dispose());
      _load(format);
      finish(false);
    }
    return done.future;
  }

  // ================================================================ app open

  void _onLifecycle(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        // Only a real trip away counts, and its clock starts once: our own
        // full-screen ads also pause the activity.
        if (_fullScreenShowing || _backgroundedAtMs != null) return;
        _backgroundedAtMs = _clock();
        _logLoadCounts();
      case AppLifecycleState.resumed:
        unawaited(_onResumed());
      case AppLifecycleState.detached:
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }

  Future<void> _onResumed() async {
    final away = _backgroundedAtMs;
    _backgroundedAtMs = null;
    final suppressed = _suppressNextAppOpen;
    _suppressNextAppOpen = false;
    final due = {..._retryOnResume};
    _retryOnResume.clear();
    due.forEach(_load);
    if (away == null || _fullScreenShowing) return;

    // A launch without network never got a consent answer; ask again, but
    // never over a board in progress (the answer may come with a form).
    if (_initDone.isCompleted && !_consentUpdated && !_onBoard) {
      await _updateConsent();
      if (_consentUpdated) await _onConsentChanged();
    }

    _ensureCounters();
    final decision = AdGate.evaluate(
      AdGateContext(
        trigger: AdTrigger.appResumed,
        nowMs: _clock(),
        counters: _counters,
        adsRemoved: _adsRemoved,
        adsEnabled: _adsEnabled,
        hasUnit: AdConfig.hasUnit(AdFormat.appOpen),
        loaded: _fresh(AdFormat.appOpen) != null,
        fullScreenShowing: _fullScreenShowing,
        backgroundedAtMs: away,
        suppressed: suppressed,
        lastAppOpenMs: _lastAppOpenMs,
        boardActive: _onBoard,
        rules: rules,
      ),
    );
    // Quick app switches are the common case and say nothing; skip them.
    if (decision.reason != AdGateReason.shortAway) _logGate(AdTrigger.appResumed, decision.reason);

    if (decision.format == AdFormat.appOpen) {
      final ad = _held.remove(AdFormat.appOpen);
      if (ad is AppOpenAd) {
        await _present<AppOpenAd>(
          ad: ad,
          format: AdFormat.appOpen,
          placement: 'resume',
          reason: decision.reason,
          attach: (cb) => ad.fullScreenContentCallback = cb,
          show: (_) => ad.show(),
        );
      }
    }

    // Hold one for the next qualifying return (never requested from the
    // background, and not at start-up where it would mostly expire unseen).
    if (_counters.completedBoards >= rules.freeBoards) _load(AdFormat.appOpen);
    // Anything that failed while we were away gets another chance.
    _load(AdFormat.rewarded);
    _load(AdFormat.rewardedInterstitial);
  }

  // ================================================================= helpers

  void _ensureCounters() {
    if (_countersLoaded) return;
    _countersLoaded = true;
    try {
      _counters = _store.read();
    } catch (e) {
      debugPrint('ads: reading gate counters failed: $e');
    }
  }

  void _save() {
    final c = _counters;
    unawaited(_store.write(c).catchError((Object e) => debugPrint('ads: saving gate counters failed: $e')));
  }

  void _notify() {
    if (!_changed.isClosed) _changed.add(null);
  }

  void _cancelPendingInterstitial() {
    final had = _pendingInterstitial != null;
    _pendingInterstitial?.cancel();
    _pendingInterstitial = null;
    _imminentInterstitial?.cancel();
    _imminentInterstitial = null;
    if (had) _activity.cancelled();
  }

  /// The opt-in caps (AdGate.rewardedCap). Logs `ad_gate` (reason `cap`)
  /// and `ad_unavailable` (reason `capped`) when one is hit.
  RewardResult? _capped(String placement, {required bool boardScoped}) {
    final limit = _limit(boardScoped: boardScoped);
    if (limit == null) return null;
    _log(AnalyticsEvents.adGate, {
      'trigger': 'opt_in',
      'reason': AdGateReason.cap,
      'scope': limit == RewardResult.boardLimit ? 'board' : 'day',
      'placement': placement,
    });
    _logUnavailable(placement, 'capped');
    return limit;
  }

  RewardResult? _limit({required bool boardScoped}) {
    _ensureCounters();
    final cap = AdGate.rewardedCap(
      boardScoped: boardScoped,
      shownThisBoard: _rewardedThisBoard,
      counters: _counters,
      nowMs: _clock(),
      rules: rules,
    );
    return switch (cap) {
      null => null,
      'board' => RewardResult.boardLimit,
      _ => RewardResult.dayLimit,
    };
  }

  /// Why an on-demand request could not even start.
  String _notReadyReason() => _initDone.isCompleted && !_canRequestAds ? 'consent' : 'not_ready';

  void _logUnavailable(String placement, String reason) {
    if (!_supported) return; // desktop / tests: there are no ads to miss
    _log(AnalyticsEvents.adUnavailable, {'placement': placement, 'reason': reason});
  }

  void _logShowFailed(AdFormat format, String placement, int code) =>
      _log(AnalyticsEvents.adShowFailed, {'format': format.key, 'placement': placement, 'code': code});

  /// Requests and fills since the last trip to the background, per format:
  /// `ad_load_failed` alone can't tell a bad fill rate from many requests.
  void _logLoadCounts() {
    for (final MapEntry(key: f, value: c) in _loadCounts.entries) {
      _log(AnalyticsEvents.adLoadStats, {
        'format': f.key,
        'requested': c.requested,
        'filled': c.filled,
        'failed': c.failed,
      });
    }
    _loadCounts.clear();
  }

  void _logGate(AdTrigger trigger, String reason, {bool? daily}) => _log(AnalyticsEvents.adGate, {
    'trigger': trigger.key,
    'reason': reason,
    if (daily != null) 'daily': daily ? 1 : 0,
  });

  void _log(String event, Map<String, Object> params) {
    unawaited(_analytics.log(event, params).catchError((Object e) => debugPrint('ads: analytics failed: $e')));
  }

  static String _snake(String camel) => camel.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m.group(0)!.toLowerCase()}');

  /// Releases timers, listeners and held ads.
  void dispose() {
    _activity.removeListener(_onActivity);
    _lifecycle?.dispose();
    _cancelPendingInterstitial();
    for (final t in [..._retryTimers.values, ..._staggerTimers, ..._boardTimers]) {
      t.cancel();
    }
    for (final f in AdFormat.values) {
      _drop(f);
    }
    unawaited(_changed.close());
  }
}

class _LoadCount {
  int requested = 0;
  int filled = 0;
  int failed = 0;
}
