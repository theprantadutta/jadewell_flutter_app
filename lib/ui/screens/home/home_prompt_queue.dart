import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../state/reminder_controller.dart';
import '../../../state/store_listing_controller.dart';
import '../../../state/update_policy.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../widgets/widgets.dart';
import '../reminder/reminder_primer_sheet.dart';
import 'plus_trial_ended_sheet.dart';
import 'update_offer_dialog.dart';

/// Home's one-prompt-per-visit queue, run at a calm moment: [settle] after
/// Home appears and only while Home is the current route (nothing pushed or
/// open on top).
///
/// 0. **App update.** Below the dashboard's minimum version:
///    [showUpdateRequiredDialog], on every Home. Otherwise (iOS: the
///    dashboard's latest version; Android: Play). The session's one check
///    starts after Home's first frame (`AppUpdateController.checkOnHome`, 5 s
///    timeout, skipped in debug). A finished download installs there and
///    then; an urgent release opens Play's full-screen update; a routine one
///    opens the "Update available" dialog ([showUpdateOfferDialog]). When
///    any of these happens, nothing else asks this session.
/// 1. **Plus trial ended**: the one "Your Plus trial has ended" offer, on the
///    first visit after a free Plus trial ran out ([maybeShowPlusTrialEndedSheet]).
/// 2. **Reminder primer**, when `ReminderController.homePromptAttempt`
///    allows it (a board cleared, setting on, OS permission missing, the
///    retry rules of `ReminderPromptPolicy`, nothing else one-time this app
///    session).
///
/// Home is rebuilt by `context.go` from the cleared screen, so returning to
/// it after the first clear (the Sprout warm-up counts) is the moment.
class HomePromptQueue extends ConsumerStatefulWidget {
  const HomePromptQueue({super.key, required this.child, this.settle = const Duration(milliseconds: 900)});

  final Widget child;
  final Duration settle;

  @override
  ConsumerState<HomePromptQueue> createState() => _HomePromptQueueState();
}

class _HomePromptQueueState extends ConsumerState<HomePromptQueue> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // The update check starts right after the first frame (memoized: once
    // per session), so it is usually answered by the time Home has settled.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(appUpdateProvider.notifier).checkOnHome());
    });
    _timer = Timer(widget.settle, () => unawaited(_run()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _homeIsCurrent => mounted && (ModalRoute.of(context)?.isCurrent ?? true);

  Future<void> _run() async {
    if (!_homeIsCurrent) return;
    final updates = ref.read(appUpdateProvider.notifier);
    final action = await updates.checkOnHome();
    if (action == UpdateAction.required) {
      // Every Home of this session, so a rebuilt one is no way around it.
      if (mounted && _homeIsCurrent) await showUpdateRequiredDialog(context, updates);
      return;
    }
    if (!mounted || !_homeIsCurrent) return; // an offer stays pending for the next visit
    if (action == UpdateAction.offer && updates.offerPending) {
      await showUpdateOfferDialog(context, updates);
      return;
    }
    if (action != UpdateAction.none) return; // Play's screen or the install had the turn
    if (await maybeShowPlusTrialEndedSheet(context, ref)) return;
    if (!mounted || !_homeIsCurrent) return;
    await _maybeAskReminder();
  }

  Future<void> _maybeAskReminder() async {
    final reminders = ref.read(reminderControllerProvider);
    final attempt = await reminders.homePromptAttempt();
    if (attempt == null || !mounted || !_homeIsCurrent) return;
    reminders.markPrimerShown();
    final yes = await showReminderPrimer(context);
    final result = await reminders.answerPrompt(accepted: yes, source: ReminderPromptSource.home);
    if (!mounted) return;
    ref.invalidate(reminderPermissionProvider);
    if (result == ReminderPromptResult.accepted) {
      showJwToast(context, AppLocalizations.of(context).reminderPromptOn);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
