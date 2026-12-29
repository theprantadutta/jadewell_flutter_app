import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../platform/analytics/analytics_service.dart';
import '../../../state/entitlement_providers.dart' show plusPriceProvider;
import '../../../state/platform_providers.dart';
import '../../../state/plus_trial.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../widgets/widgets.dart';

/// The one "Your Plus trial has ended" offer (docs/IAP.md, "Plus trial"), asked
/// by `HomePromptQueue` on the first calm Home visit after the trial ran out.
/// Never shown again, whatever the answer. "Keep Plus" opens the Store screen
/// (both offers, Plus preselected); logged as `plus_trial_end_offer`.
///
/// Returns whether the sheet was shown.
Future<bool> maybeShowPlusTrialEndedSheet(BuildContext context, WidgetRef ref) async {
  final trial = ref.read(plusTrialProvider.notifier);
  if (!trial.shouldOfferAfterEnd()) return false;
  await trial.markEndOfferShown();
  if (!context.mounted) return false;
  final analytics = ref.read(analyticsProvider);
  void log(String action) => unawaited(analytics.log(AnalyticsEvents.plusTrialEndOffer, {'action': action}));
  log('shown');
  final keep = await showJwModal<bool>(
    context,
    builder: (_) => _PlusTrialEndedSheet(price: ref.read(plusPriceProvider)),
  );
  log(keep == true ? 'get_plus' : 'dismiss');
  if (keep == true && context.mounted) unawaited(context.push(AppRoutes.storeFrom('trial_ended')));
  return true;
}

class _PlusTrialEndedSheet extends ConsumerWidget {
  const _PlusTrialEndedSheet({this.price});

  /// Plus's store price, when the store has it ("Keep Plus · $2.99").
  final String? price;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final haptics = ref.read(hapticsProvider);
    return JwDialog(
      title: l.plusTrialEndedTitle,
      body: l.plusTrialEndedBody,
      actions: [
        JwButton.primary(
          key: const ValueKey('trial-ended-keep'),
          label: price == null ? l.plusTrialEndedKeep : '${l.plusTrialEndedKeep} · $price',
          expand: true,
          onHaptic: haptics.selection,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        JwButton.tertiary(
          key: const ValueKey('trial-ended-not-now'),
          label: l.storeNotNow,
          expand: true,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}
