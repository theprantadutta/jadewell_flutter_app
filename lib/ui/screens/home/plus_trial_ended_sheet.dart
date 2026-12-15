import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../platform/analytics/analytics_service.dart';
import '../../../state/entitlement_providers.dart' show plusPriceProvider;
import '../../../state/platform_providers.dart';
import '../../../state/plus_trial.dart';
import '../../components/components.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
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
  final keep = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: JwBase.transparent,
    elevation: 0,
    useSafeArea: true,
    isScrollControlled: true,
    barrierColor: context.jw.scrim,
    builder: (context) => _PlusTrialEndedSheet(price: ref.read(plusPriceProvider)),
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
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final haptics = ref.read(hapticsProvider);
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: JwSheet(
          semanticLabel: l.plusTrialEndedTitle,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              const Center(child: IconBadge(icon: JwIcons.sparkle, fill: JwFill.purple, size: 56)),
              const SizedBox(height: 16),
              Text(l.plusTrialEndedTitle, textAlign: TextAlign.center, style: jw.text.h3.copyWith(fontSize: 21)),
              const SizedBox(height: 6),
              Text(l.plusTrialEndedBody, textAlign: TextAlign.center, style: jw.text.body.copyWith(color: jw.textMuted)),
              const SizedBox(height: 22),
              JwButton.primary(
                key: const ValueKey('trial-ended-keep'),
                label: price == null ? l.plusTrialEndedKeep : '${l.plusTrialEndedKeep} · $price',
                icon: JwIcons.sparkle,
                expand: true,
                onHaptic: haptics.selection,
                onPressed: () => Navigator.of(context).pop(true),
              ),
              const SizedBox(height: 6),
              JwButton.tertiary(
                key: const ValueKey('trial-ended-not-now'),
                label: l.storeNotNow,
                expand: true,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
