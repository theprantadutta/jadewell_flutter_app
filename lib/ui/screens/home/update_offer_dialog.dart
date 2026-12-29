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
    body: l.updateOfferBody,
    confirmLabel: l.updateOfferNow,
    cancelLabel: l.updateOfferLater,
  );
  if (accepted) {
    await updates.acceptOffer();
  } else {
    await updates.snoozeOffer();
  }
}
