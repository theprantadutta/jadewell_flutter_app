import 'package:material_ui/material_ui.dart';

import '../../platform/ads/ad_service.dart';
import '../l10n/generated/app_localizations.dart';
import 'jw_icon.dart';
import 'jw_toast_overlay.dart';

/// Tells the player why a rewarded offer (video or Plus) gave nothing. Every
/// rewarded placement calls it for any result but [RewardResult.earned]: a
/// tapped offer must never just close. [closedEarly] and [notApplied] replace
/// the general wording where a screen has a better one.
void showRewardToast(
  BuildContext context,
  RewardResult result, {
  String? closedEarly,
  String? notApplied,
  double lift = 0,
}) {
  if (result.granted) return;
  final l = AppLocalizations.of(context);
  final (message, icon) = switch (result) {
    RewardResult.earned => ('', JwIcons.check),
    RewardResult.boardLimit => (l.gamePlusLimit, JwIcons.info),
    RewardResult.dayLimit => (l.rewardDayLimit, JwIcons.info),
    RewardResult.offline => (l.commonOffline, JwIcons.info),
    RewardResult.unavailable => (l.gameRewardUnavailable, JwIcons.video),
    RewardResult.closedEarly => (closedEarly ?? l.rewardClosedEarly, JwIcons.video),
    RewardResult.notApplied => (notApplied ?? l.gameRewardUnavailable, JwIcons.info),
  };
  showJwToast(context, message, icon: icon, hold: kProblemToastHold, lift: lift);
}
