import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/catalogue.dart';
import '../../../platform/ads/ad_service.dart';
import '../../../platform/analytics/analytics_service.dart';
import '../../../state/data_providers.dart';
import '../../../state/entitlement_providers.dart' show plusPriceProvider;
import '../../../state/platform_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../widgets/reward_toast.dart';
import '../../widgets/widgets.dart';
import '../game/game_modals.dart' show GetPlusLink;
import 'layout_labels.dart';

/// "Unlock [LayoutInfo.name] now? Watch a short video" for a locked layout. On a
/// completed rewarded ad the layout is unlocked and `layout_unlock_ad` logged.
/// With Jadewell Plus the same sheet unlocks it without a video. Logged as
/// `reward_offer` kind `unlock` (shown / accepted / declined / unavailable /
/// plus), like the other offers.
Future<void> showUnlockLayoutSheet(BuildContext context, WidgetRef ref, LayoutInfo info) async {
  final l = AppLocalizations.of(context);
  final analytics = ref.read(analyticsProvider);
  final ads = ref.read(adServiceProvider);
  final plus = ads.plus;
  final canGetPlus = !plus && ref.read(plusPriceProvider) != null;
  void log(String result) =>
      unawaited(analytics.log(AnalyticsEvents.rewardOffer, {'layout_id': info.id, 'kind': 'unlock', 'result': result}));
  log('shown');
  Future<RewardResult> unlock() async {
    var result = RewardResult.unavailable;
    try {
      result = await ads.showRewarded(RewardedPlacement.unlockLayout);
    } catch (e, st) {
      ref.read(crashReporterProvider).recordNonFatal(e, st, reason: 'ad_unlock_throw');
    }
    log(result.granted ? (plus ? 'plus' : 'accepted') : 'unavailable');
    if (result.granted) {
      await ref.read(progressRepositoryProvider).unlockWithAd(info.id);
      unawaited(analytics.log(AnalyticsEvents.layoutUnlockAd, {'layout_id': info.id}));
      ref.read(hapticsProvider).success();
    }
    return result;
  }

  // The sheet stays up, busy, while the video loads and plays.
  var getPlus = false;
  final result = await showJwModal<RewardResult>(
    context,
    builder: (context) =>
        _UnlockSheet(info: info, plus: plus, unlock: unlock, onGetPlus: canGetPlus ? () => getPlus = true : null),
  );
  if (result == null) {
    log('declined');
    if (getPlus && context.mounted) unawaited(context.push(AppRoutes.storeFrom('unlock_sheet')));
    return;
  }
  if (!context.mounted) return;
  final name = LayoutLabels.layoutName(l, info);
  const lift = 84.0; // clear of the collection's bottom button
  result.granted
      ? showJwToast(context, l.unlockSheetDone(name), icon: JwIcons.check, lift: lift)
      : showRewardToast(context, result, closedEarly: l.unlockSheetFailed(name), lift: lift);
}

class _UnlockSheet extends ConsumerStatefulWidget {
  const _UnlockSheet({required this.info, required this.unlock, this.plus = false, this.onGetPlus});

  final LayoutInfo info;

  /// Plays the ad (Plus: none) and unlocks; the sheet closes with the result.
  final Future<RewardResult> Function() unlock;

  /// Jadewell Plus: "Unlock", no video.
  final bool plus;

  /// Shows the quiet "Get Plus · no videos" link. The sheet closes first.
  final VoidCallback? onGetPlus;

  @override
  ConsumerState<_UnlockSheet> createState() => _UnlockSheetState();
}

class _UnlockSheetState extends ConsumerState<_UnlockSheet> {
  bool _busy = false;

  Future<void> _unlock() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await widget.unlock();
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final info = widget.info;
    final plus = widget.plus;
    return PopScope(
      canPop: !_busy,
      child: JwDialog(
        leading: const JwDisc(icon: JwIcons.lock),
        title: l.unlockSheetTitle(LayoutLabels.layoutName(l, info)),
        body: '${plus ? l.unlockSheetPlusBody : l.unlockSheetBody} · ${LayoutLabels.meta(l, info)}',
        actions: [
          JwButton.primary(
            label: plus ? l.unlockSheetPlusUnlock : (_busy ? l.gameRewardLoading : l.unlockSheetWatch),
            icon: plus ? JwIcons.sparkle : JwIcons.video,
            expand: true,
            busy: _busy,
            onHaptic: ref.read(hapticsProvider).selection,
            onPressed: _unlock,
          ),
          JwButton.tertiary(
            label: l.unlockSheetNotNow,
            expand: true,
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
          ),
          if (widget.onGetPlus != null)
            GetPlusLink(
              onPressed: _busy
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onGetPlus!();
                    },
            ),
        ],
        child: Center(
          child: SizedBox(width: 104, height: 84, child: JwSilhouette(tiles: LayoutLabels.tiles(info))),
        ),
      ),
    );
  }
}
