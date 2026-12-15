import 'package:flutter/foundation.dart';

/// How long taps are held around a full-screen ad: from this long before an
/// automatic ad shows until it is on screen, and for this long after any
/// full-screen ad is dismissed (the player's thumb is often still moving
/// towards where the close button was). AdMob counts taps that land on an
/// ad by accident, or on the screen under it, as invalid traffic.
const kAdTapGuard = Duration(milliseconds: 700);

/// Where the app's own full-screen ads stand.
enum AdPhase {
  /// No full-screen ad decided or on screen.
  idle,

  /// An automatic ad (the post-clear interstitial) was decided and waits
  /// for its moment. Taps still count.
  pending,

  /// The ad shows within [kAdTapGuard]: taps are held.
  imminent,

  /// A full-screen ad is on screen (or being presented).
  showing,
}

/// A process-wide signal of what the ads are doing, for the UI's tap guard
/// (`AdTapGuard`) and for the ad service's own "is a board on screen" check.
/// `AdServiceImpl` writes the phase; the game screen reports itself.
///
/// It lives outside the `AdService` interface so test fakes of the service
/// need not implement it; tests drive a fresh instance instead.
class AdActivity extends ChangeNotifier {
  AdActivity();

  /// The app's instance (the default for `AdServiceImpl` and `AdTapGuard`).
  static final AdActivity instance = AdActivity();

  AdPhase _phase = AdPhase.idle;
  int _dismissals = 0;
  int _boardScreens = 0;

  AdPhase get phase => _phase;

  /// True while taps on the screen under the ad must be held.
  bool get holdsTaps => _phase == AdPhase.imminent || _phase == AdPhase.showing;

  /// Increments every time a full-screen ad that was on screen goes away.
  /// Guards start their post-ad window when it changes.
  int get dismissals => _dismissals;

  /// A board (collection or daily) is the screen in front.
  bool get boardOnScreen => _boardScreens > 0;

  void _set(AdPhase p) {
    if (p == _phase) return;
    _phase = p;
    notifyListeners();
  }

  /// An automatic ad was decided and will show shortly.
  void pending() => _set(AdPhase.pending);

  /// The decided ad shows within [kAdTapGuard].
  void imminent() => _set(AdPhase.imminent);

  /// A full-screen ad is being presented.
  void showing() => _set(AdPhase.showing);

  /// A decided ad will not show after all (cancelled, failed to show).
  /// No post-ad window: nothing covered the screen.
  void cancelled() => _set(AdPhase.idle);

  /// A full-screen ad that was on screen was dismissed.
  void dismissed() {
    _phase = AdPhase.idle;
    _dismissals++;
    notifyListeners();
  }

  /// The game screen came up / went away.
  void boardScreenEntered() {
    _boardScreens++;
    if (_boardScreens == 1) notifyListeners();
  }

  void boardScreenLeft() {
    if (_boardScreens == 0) return;
    _boardScreens--;
    if (_boardScreens == 0) notifyListeners();
  }

  /// Back to a fresh state (tests).
  @visibleForTesting
  void reset() {
    _phase = AdPhase.idle;
    _dismissals = 0;
    _boardScreens = 0;
    notifyListeners();
  }
}
