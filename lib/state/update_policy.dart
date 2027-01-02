import '../platform/store_listing/store_listing_service.dart';

/// What Home does with Play's answer to the session's update check.
enum UpdateAction {
  /// Nothing this session.
  none,

  /// Jadewell's own "Update available" dialog: Update now runs Play's
  /// full-screen update (Play installs and restarts the app by itself),
  /// Later snoozes.
  offer,

  /// Play's full-screen update straight away, without Later. Only for a
  /// release marked urgent (priority >= [UpdatePolicy.urgentPriority]).
  immediate,

  /// A background download from an earlier session has finished: install it
  /// now, on Home before a board starts (the app restarts).
  installDownloaded,

  /// This version is below the dashboard's minimum: a dialog without a way
  /// past it until the player has updated.
  required,
}

/// The update decision, kept pure so it can be tested.
///
/// Play never installs an update on the app's behalf; the player always says
/// yes first. A routine release is offered once per session at most, and
/// "Later" leaves it alone for [snooze]. A release published with update
/// priority >= [urgentPriority] (Play Developer API; a console upload is 0)
/// is an emergency: Play's full-screen update runs at once, through the
/// snooze, with no Later.
///
/// Cross-app write-up: in-app-update-flow.md (self-improvements).
abstract final class UpdatePolicy {
  /// Play's priority scale is 0–5.
  static const int urgentPriority = 4;

  /// How long Later (or backing out of Play's screen) is left alone.
  static const Duration snooze = Duration(hours: 48);

  static UpdateAction decide(UpdateCheck check, {required DateTime? snoozedUntil, required DateTime now}) {
    if (check.state == UpdateState.downloaded) return UpdateAction.installDownloaded;
    if (check.state != UpdateState.available || !check.immediateAllowed) return UpdateAction.none;
    if (check.priority >= urgentPriority) return UpdateAction.immediate;
    if (snoozedUntil != null && now.isBefore(snoozedUntil)) return UpdateAction.none;
    return UpdateAction.offer;
  }
}
