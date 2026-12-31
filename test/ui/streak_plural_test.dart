import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/ui/l10n/generated/app_localizations.dart';

void main() {
  List<String> streaks(String code, int n) {
    final l = lookupAppLocalizations(Locale(code));
    return [l.homeDailyStreak(n), l.reminderStreakTitle(n), l.dailyRepairTitle(n), l.dailyRepairDone(n)];
  }

  test('a streak of one day is singular', () {
    for (final (code, plural) in [('en', 'days'), ('es', 'días'), ('pt', 'dias'), ('de', 'Tage-'), ('it', 'giorni')]) {
      for (final s in streaks(code, 1)) {
        expect(s, allOf(contains('1'), isNot(contains(plural))), reason: code);
      }
      for (final s in streaks(code, 7)) {
        expect(s, contains('7'), reason: code);
      }
    }
    expect(streaks('es', 7).first, 'Racha de 7 días');
    expect(streaks('de', 1).first, '1-Tages-Serie');
  });
}
