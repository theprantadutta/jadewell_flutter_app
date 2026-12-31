/// Where a rewarded ad is offered (docs/ARCHITECTURE.md §7).
enum RewardedPlacement { hint, shuffle, unlockLayout, streakRepair }

/// Rewarded-interstitial offers (shown after an intro sheet with Skip).
enum RewardedInterstitialPlacement { headStart, secondChance }

/// How a rewarded request ended. Everything but [earned] has a message for
/// the player (`showRewardToast`): a tapped offer never fails silently.
enum RewardResult {
  /// The reward is due (the SDK's reward callback fired, or Plus).
  earned,

  /// This board's hints + shuffles cap is reached.
  boardLimit,

  /// Today's rewarded cap is reached.
  dayLimit,

  /// No ad could load because the device is offline.
  offline,

  /// No ad to show (no fill, consent, SDK not ready) or it failed to show.
  unavailable,

  /// The player closed the ad before it paid out.
  closedEarly,

  /// The ad paid out, but the board could not take the reward (no solvable
  /// shuffle). Set by the game, never by the ad service.
  notApplied;

  bool get granted => this == earned;
}

/// AdMob behind an interface (docs/ADS.md). The real implementation is
/// `ad_service_impl.dart` (main.dart only); [FakeAdService] simulates ads so
/// screens and tests run anywhere.
abstract interface class AdService {
  /// Consent (UMP, then ATT on iOS), SDK start and preloads. Call after the
  /// first frame; never awaited by app start.
  Future<void> init();

  /// True once the player bought Remove ads (interstitials and app open
  /// stop; both opt-in rewarded formats stay).
  bool get adsRemoved;

  /// Fed from the entitlements (the IAP layer): true with Remove ads or Plus.
  void setAdsRemoved(bool removed);

  /// True once the player owns Jadewell Plus: every rewarded placement
  /// grants its reward at once, without an ad ([showRewarded] and
  /// [showRewardedInterstitial] complete earned immediately). The per-board
  /// cap on hints + shuffles still applies (same difficulty as with
  /// videos); the daily ad cap does not (no ad is shown). docs/ADS.md.
  bool get plus;

  /// Fed from the Plus entitlement (the IAP layer).
  void setPlus(bool plus);

  /// UMP says a privacy options entry point must be offered (Settings shows
  /// "Ad privacy choices" only then).
  bool get privacyOptionsRequired;

  /// Shows the UMP privacy options form so the player can change consent.
  /// False when the form could not open (offline, no form): tell the player.
  Future<bool> showPrivacyOptions();

  /// A board is on screen and playable. Cancels an interstitial still
  /// waiting to show for the previous clear, so no ad ever lands mid-board.
  void onBoardStarted();

  bool isRewardedReady(RewardedPlacement placement);

  /// The limit that would refuse another extra hint or shuffle now, or null.
  /// Asked before offering one, so the game never offers what it can't give.
  RewardResult? get boardHelpLimit;

  /// Shows a rewarded ad. Completes [RewardResult.earned] ONLY if the SDK's reward callback
  /// fired (never on open), or at once with [plus]. Callers grant the reward
  /// themselves.
  Future<RewardResult> showRewarded(RewardedPlacement placement);

  Future<RewardResult> showRewardedInterstitial(RewardedInterstitialPlacement placement);

  /// Called when a board is cleared; the implementation's pure gate decides
  /// (frequency cap, first-2-boards rule, ads removed) and may show an
  /// interstitial. Completes as soon as the gate has decided: true if an
  /// interstitial will show (shortly after, over the cleared screen; the
  /// cleared screen then skips the "Head start" offer for this board).
  Future<bool> onBoardCleared({required bool isDaily});
}

/// Debug stand-in: rewarded ads "play" for 600 ms and always reward.
class FakeAdService implements AdService {
  FakeAdService({this.adsRemoved = false, this.plus = false, this.privacyOptionsRequired = true});

  @override
  bool adsRemoved;

  @override
  bool plus;

  /// Placements granted through [plus] (no "video" played).
  final plusGrants = <Object>[];

  @override
  bool privacyOptionsRequired;

  /// How many times the privacy options form was "shown".
  int privacyOptionsShown = 0;

  @override
  Future<void> init() async {}

  @override
  void setAdsRemoved(bool removed) => adsRemoved = removed;

  @override
  void setPlus(bool plus) => this.plus = plus;

  @override
  Future<bool> showPrivacyOptions() async {
    privacyOptionsShown++;
    return true;
  }

  @override
  void onBoardStarted() {}

  @override
  RewardResult? get boardHelpLimit => null;

  @override
  bool isRewardedReady(RewardedPlacement placement) => true;

  @override
  Future<RewardResult> showRewarded(RewardedPlacement placement) async {
    if (plus) {
      plusGrants.add(placement);
      return RewardResult.earned;
    }
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return RewardResult.earned;
  }

  @override
  Future<RewardResult> showRewardedInterstitial(RewardedInterstitialPlacement placement) async {
    if (plus) {
      plusGrants.add(placement);
      return RewardResult.earned;
    }
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return RewardResult.earned;
  }

  @override
  Future<bool> onBoardCleared({required bool isDaily}) async => false;
}
