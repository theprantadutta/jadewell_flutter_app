import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../state/data_providers.dart';
import '../../../state/reminder_controller.dart';
import '../reminder/reminder_primer_sheet.dart';

/// The reminder primer on the cleared screen, for players who go board to
/// board and never reach Home (where `HomePromptQueue` asks). Same
/// policy as Home (`ReminderController.homePromptAttempt`: setting on, OS
/// permission missing, retry rules, once per app session, never in the
/// session of the review prompt), plus: never after the starter board
/// alone, so it comes with the 2nd lifetime clear or the first non-starter
/// one. The caller keeps it out of a visit with an interstitial or the
/// review prompt.
///
/// Returns the answer if the primer was opened (the caller offers nothing
/// else in this visit), null if it was not.
Future<ReminderPromptResult?> maybeAskReminderOnCleared(BuildContext context, WidgetRef ref, {required bool starter}) async {
  bool current() => context.mounted && (ModalRoute.of(context)?.isCurrent ?? true);
  if (!current()) return null;
  if (starter) {
    try {
      final stats = await ref.read(statsRepositoryProvider).watch().first;
      if (stats.boardsCleared < 2) return null;
    } catch (_) {
      return null;
    }
  }
  if (!current()) return null;
  final reminders = ref.read(reminderControllerProvider);
  final attempt = await reminders.homePromptAttempt();
  if (attempt == null || !current() || !context.mounted) return null;
  reminders.markPrimerShown();
  final yes = await showReminderPrimer(context);
  // ReminderPromptSource has no `cleared` value yet; the policy and the
  // ask count are shared with Home.
  final result = await reminders.answerPrompt(accepted: yes, source: ReminderPromptSource.cleared);
  if (context.mounted) ref.invalidate(reminderPermissionProvider);
  return result;
}
