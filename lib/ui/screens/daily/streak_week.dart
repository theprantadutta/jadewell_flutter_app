import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/progress.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/widgets.dart';

/// "Your streak": how many days in a row, and this week day by day.
class StreakWeek extends StatelessWidget {
  const StreakWeek({super.key, required this.daily, this.note});

  final DailyStatus daily;

  /// A muted line under the title ("day streak · best 9").
  final String? note;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    final today = DateTime.parse(daily.date);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final narrow = DateFormat('EEEEE', l.localeName);
    final full = DateFormat('EEEE', l.localeName);
    return JwPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(header: true, child: Text(l.dailyStreak, style: jw.text.h2)),
              ),
              JwIcon(JwIcons.flame, size: 20, color: jw.textPrimary),
              const SizedBox(width: 9),
              Text('${daily.streak} ${l.dailyStreakDays(daily.streak)}', style: jw.text.body),
            ],
          ),
          if (note != null) Text(note!, style: jw.text.callout.copyWith(color: jw.textMuted)),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, box) {
              final bead = ((box.maxWidth - 6 * 8) / 7).clamp(26.0, 34.0);
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < 7; i++)
                    () {
                      final day = monday.add(Duration(days: i));
                      final done = i < daily.weekDone.length && daily.weekDone[i];
                      final isToday = i == today.weekday - 1;
                      return Semantics(
                        label: done
                            ? l.dailyDayDone(full.format(day))
                            : (isToday ? l.dailyDayToday(full.format(day)) : full.format(day)),
                        excludeSemantics: true,
                        child: Column(
                          children: [
                            _Day(done: done, today: isToday, size: bead),
                            const SizedBox(height: 6),
                            Text(narrow.format(day), style: jw.text.callout.copyWith(color: jw.textMuted)),
                          ],
                        ),
                      );
                    }(),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// A day: jade with a check when done, a ring for today, a pale dot otherwise.
///
/// Motion: a day that gets done while on screen (a mended streak) fills with
/// jade first, then its check is drawn (280 ms). Reduce motion: a cut.
class _Day extends StatelessWidget {
  const _Day({required this.done, required this.today, required this.size});

  final bool done;
  final bool today;
  final double size;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return AnimatedContainer(
      duration: JwReduceMotion.of(context) ? Duration.zero : JwMotion.quick,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: done ? jw.accent : jw.disc,
        shape: BoxShape.circle,
        border: today && !done ? Border.all(color: jw.textPrimary, width: 2) : null,
      ),
      child: Center(
        child: JwDrawnCheck(on: done, size: size * 0.5, color: jw.onAccent),
      ),
    );
  }
}
