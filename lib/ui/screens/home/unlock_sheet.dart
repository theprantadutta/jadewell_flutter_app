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
import '../../theme/jw_palette.dart';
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
  final choice = await showJwModal<_UnlockChoice>(
    context,
    builder: (context) => _UnlockSheet(info: info, plus: plus, canGetPlus: canGetPlus),
  );
  if (choice != _UnlockChoice.unlock) {
    log('declined');
    if (choice == _UnlockChoice.getPlus && context.mounted) {
      unawaited(context.push(AppRoutes.storeFrom('unlock_sheet')));
    }
    return;
  }
  var rewarded = false;
  try {
    rewarded = await ads.showRewarded(RewardedPlacement.unlockLayout);
  } catch (e, st) {
    ref.read(crashReporterProvider).recordNonFatal(e, st, reason: 'ad_unlock_throw');
  }
  log(rewarded ? (plus ? 'plus' : 'accepted') : 'unavailable');
  if (rewarded) {
    await ref.read(progressRepositoryProvider).unlockWithAd(info.id);
    unawaited(ref.read(analyticsProvider).log(AnalyticsEvents.layoutUnlockAd, {'layout_id': info.id}));
    ref.read(hapticsProvider).success();
  }
  if (!context.mounted) return;
  final message = rewarded
      ? l.unlockSheetDone(LayoutLabels.layoutName(l, info))
      : l.unlockSheetFailed(LayoutLabels.layoutName(l, info));
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: JwToast(message: message, icon: rewarded ? JwIcons.check : JwIcons.info),
          ),
        ),
        backgroundColor: JwBase.transparent,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 2400),
      ),
    );
}

enum _UnlockChoice { unlock, notNow, getPlus }

class _UnlockSheet extends ConsumerWidget {
  const _UnlockSheet({required this.info, this.plus = false, this.canGetPlus = false});

  final LayoutInfo info;

  /// Jadewell Plus: "Unlock", no video.
  final bool plus;

  /// Show the quiet "Get Plus · no videos" link.
  final bool canGetPlus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    void pop(_UnlockChoice c) => Navigator.of(context).pop(c);
    return JwDialog(
      leading: const JwDisc(icon: JwIcons.lock),
      title: l.unlockSheetTitle(LayoutLabels.layoutName(l, info)),
      body: '${plus ? l.unlockSheetPlusBody : l.unlockSheetBody} · ${LayoutLabels.meta(l, info)}',
      actions: [
        JwButton.primary(
          label: plus ? l.unlockSheetPlusUnlock : l.unlockSheetWatch,
          icon: plus ? JwIcons.sparkle : JwIcons.video,
          expand: true,
          onHaptic: ref.read(hapticsProvider).selection,
          onPressed: () => pop(_UnlockChoice.unlock),
        ),
        JwButton.tertiary(label: l.unlockSheetNotNow, expand: true, onPressed: () => pop(_UnlockChoice.notNow)),
        if (canGetPlus) GetPlusLink(onPressed: () => pop(_UnlockChoice.getPlus)),
      ],
      child: Center(
        child: SizedBox(width: 104, height: 84, child: JwSilhouette(tiles: LayoutLabels.tiles(info))),
      ),
    );
  }
}
