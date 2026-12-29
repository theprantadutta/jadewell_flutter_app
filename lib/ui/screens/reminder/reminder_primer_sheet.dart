import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../widgets/widgets.dart';

/// Opens the reminder primer. True for "Turn on
/// reminders"; false or null for "Not now" or a dismiss.
Future<bool> showReminderPrimer(BuildContext context) async =>
    await showJwModal<bool>(context, builder: (_) => const ReminderPrimerSheet()) ?? false;

/// The reminder primer ("Never miss a daily board"): says what the daily
/// reminder brings in Jadewell's own words before the one-shot OS dialog,
/// which only "Turn on reminders" leads to (`ReminderController.answerPrompt`).
/// Opened by Home at a calm moment and by Settings → Daily reminder.
class ReminderPrimerSheet extends StatelessWidget {
  const ReminderPrimerSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return JwDialog(
      leading: const JwDisc(icon: JwIcons.clock),
      title: l.reminderPromptTitle,
      body: l.reminderPromptBody,
      actions: [
        JwButton.primary(label: l.reminderPromptYes, expand: true, onPressed: () => Navigator.of(context).pop(true)),
        JwButton.tertiary(
          label: l.reminderPromptNotNow,
          expand: true,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
      child: JwListGroup(
        children: [
          JwListRow(icon: JwIcons.cal, title: l.reminderPromptFreshTitle, subtitle: l.reminderPromptFreshBody),
          JwListRow(icon: JwIcons.flame, title: l.reminderPromptStreakTitle, subtitle: l.reminderPromptStreakBody),
          JwListRow(icon: JwIcons.moon, title: l.reminderPromptQuietTitle, subtitle: l.reminderPromptQuietBody),
        ],
      ),
    );
  }
}
