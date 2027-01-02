import 'package:material_ui/material_ui.dart';

import '../../../state/store_listing_controller.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../widgets/widgets.dart';

/// "Update available" on Home: Update now / Later. Update now hands over to
/// Play's full-screen update, which downloads, installs and reopens
/// Jadewell by itself (no Restart button to forget). Later, back and a tap
/// outside all snooze the offer ([AppUpdateController.snoozeOffer]).
Future<void> showUpdateOfferDialog(BuildContext context, AppUpdateController updates) async {
  final l = AppLocalizations.of(context);
  updates.markOfferShown();
  final accepted = await showJwConfirm(
    context,
    title: l.updateOfferTitle,
    body: updates.opensStore ? l.updateOfferStoreBody : l.updateOfferBody,
    confirmLabel: l.updateOfferNow,
    cancelLabel: l.updateOfferLater,
  );
  if (accepted) {
    final opened = await updates.acceptOffer();
    if (!opened && context.mounted) showJwToast(context, l.updateStoreFailed);
  } else {
    await updates.snoozeOffer();
  }
}

/// This version is below the dashboard's minimum: the only way on is the
/// update. Stays up behind the store, so coming back without updating
/// changes nothing. Progress is on the device and survives the update.
Future<void> showUpdateRequiredDialog(BuildContext context, AppUpdateController updates) {
  final l = AppLocalizations.of(context);
  return showJwModal<void>(
    context,
    dismissible: false,
    builder: (ctx) => PopScope(
      canPop: false,
      child: JwDialog(
        leading: const JwDisc(icon: JwIcons.download),
        title: l.updateRequiredTitle,
        body: l.updateRequiredBody,
        actions: [
          JwButton.primary(
            label: l.updateOfferNow,
            expand: true,
            onPressed: () async {
              final opened = await updates.runRequiredUpdate();
              if (!opened && ctx.mounted) showJwToast(ctx, l.updateStoreFailed);
            },
          ),
        ],
      ),
    ),
  );
}
