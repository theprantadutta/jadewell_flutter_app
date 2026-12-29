import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/state/plus_trial.dart';
import 'package:jadewell_flutter_app/ui/screens/home/plus_trial_ended_sheet.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../meta_checks.dart';
import 'screen_harness.dart';

/// "Your Plus trial has ended": asked once, and it fits in every language.
void main() {
  setUpAll(loadJwFonts);

  late RecordingAnalytics analytics;

  Future<void> pump(WidgetTester tester, {Size size = const Size(390, 844), Brightness? brightness}) async {
    analytics = RecordingAnalytics();
    await pumpScreen(
      tester,
      initial: '/test',
      screens: {
        '/test': (_) => Consumer(
          builder: (context, ref, _) => Center(
            child: TextButton(onPressed: () => maybeShowPlusTrialEndedSheet(context, ref), child: const Text('ask')),
          ),
        ),
      },
      size: size,
      brightness: brightness ?? Brightness.light,
      trial: PlusTrial(startedAt: DateTime.utc(2026, 12), endsAt: DateTime.utc(2026, 12, 4)),
      overrides: [analyticsProvider.overrideWithValue(analytics)],
    );
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
  }

  testWidgets('shown once; Not now closes it for good', (tester) async {
    await pump(tester);
    expect(find.text('Your Plus trial has ended'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('trial-ended-not-now')));
    await tester.pumpAndSettle();
    expect(
      [
        for (final e in analytics.events)
          if (e.$1 == AnalyticsEvents.plusTrialEndOffer) e.$2['action'],
      ],
      ['shown', 'dismiss'],
    );
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
    expect(find.text('Your Plus trial has ended'), findsNothing);
  });

  for (final b in Brightness.values) {
    testWidgets('trial ended shots ${b.name}', skip: !shotsEnabled, (tester) async {
      await pump(tester, brightness: b);
      await maybeShot(tester, 'trial_ended_${b.name}');
    });
  }

  for (final c in overflowCases()) {
    testWidgets('trial ended · ${c.tag}: no overflow', (tester) async {
      applyCase(tester, c);
      await pump(tester, size: c.size, brightness: c.brightness);
      expect(find.text(caseL10n(c).plusTrialEndedTitle), findsOneWidget);
      await expectNoOverflow(tester);
    });
  }
}
