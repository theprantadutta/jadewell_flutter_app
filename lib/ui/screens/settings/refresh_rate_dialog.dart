import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../platform/analytics/analytics_service.dart';
import '../../../state/platform_providers.dart';
import '../../../state/refresh_rate_controller.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/widgets.dart';

/// Picks the refresh rate. It stays open after a pick, because what matters is
/// what the phone does with it.
Future<void> showRefreshRateDialog(BuildContext context) =>
    showJwModal<void>(context, builder: (_) => const RefreshRateDialog());

/// Under the Settings row: the choice, or why the phone doesn't follow it.
String refreshRateSummary(AppLocalizations l, RefreshRateState s) {
  final wanted = s.wanted;
  if (_holdNote(l, s) case final note?) return note;
  if (wanted == null) return '${l.settingsRefreshAuto} · ${l.settingsRefreshAutoHint}';
  return [l.settingsRefreshHz('$wanted'), ?_hint(l, s, wanted)].join(' · ');
}

String? _hint(AppLocalizations l, RefreshRateState s, int hz) {
  if (hz == s.rates!.choices.last) return l.settingsRefreshSmoothest;
  return hz == s.rates!.choices.first ? l.settingsRefreshSaver : null;
}

String? _holdNote(AppLocalizations l, RefreshRateState s) => switch (s.hold) {
  null => null,
  RefreshHold.phone => l.settingsRefreshHeldBack('${s.rates!.current.round()}'),
  RefreshHold.batterySaver => l.settingsHighRefreshBatterySaver,
  RefreshHold.heat => l.settingsRefreshHot,
};

class RefreshRateDialog extends ConsumerWidget {
  const RefreshRateDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    final s = ref.watch(refreshRateProvider);
    final rates = s.rates;
    if (rates == null) return const SizedBox.shrink();
    final haptic = ref.watch(hapticsProvider).selection;
    final note = _holdNote(l, s);

    Widget option(int choice, String title, String? hint) {
      final chosen = choice == (s.wanted ?? RefreshRateState.auto);
      return Semantics(
        selected: chosen,
        child: JwListRow(
          key: ValueKey('refresh-rate-$choice'),
          title: title,
          subtitle: hint,
          trailing: chosen ? JwIcon(JwIcons.check, size: 20, color: jw.accent) : null,
          onHaptic: haptic,
          onTap: () {
            if (chosen) return;
            unawaited(ref.read(refreshRateProvider.notifier).choose(choice));
            unawaited(
              ref.read(analyticsProvider).log(AnalyticsEvents.settingsChanged, {
                'setting': 'refresh_rate',
                'setting_value': choice == RefreshRateState.auto ? 'auto' : '$choice',
              }),
            );
          },
        ),
      );
    }

    return JwDialog(
      leading: const JwDisc(icon: JwIcons.gauge),
      title: l.settingsRefreshRate,
      body: l.settingsHighRefreshHint('${rates.choices.last}'),
      actions: [
        if (rates.locked || s.hold == RefreshHold.phone) ...[
          JwButton.primary(
            key: const ValueKey('refresh-rate-open-settings'),
            label: l.settingsRefreshOpenSettings,
            expand: true,
            onHaptic: haptic,
            onPressed: () async {
              final opened = await ref.read(displayServiceProvider).openSettings();
              if (!opened && context.mounted) showJwToast(context, l.settingsRefreshOpenFailed);
            },
          ),
          const SizedBox(height: 10),
        ],
        JwButton.secondary(
          label: l.storeDone,
          expand: true,
          onHaptic: haptic,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          JwListGroup(
            children: [
              option(RefreshRateState.auto, l.settingsRefreshAuto, l.settingsRefreshAutoHint),
              for (final hz in rates.choices) option(hz, l.settingsRefreshHz('$hz'), _hint(l, s, hz)),
            ],
          ),
          const SizedBox(height: 14),
          if (rates.current > 0)
            Semantics(
              liveRegion: true,
              child: Text(
                l.settingsHighRefreshNow('${rates.current.round()}'),
                key: const ValueKey('refresh-rate-now'),
                textAlign: TextAlign.center,
                style: jw.text.title,
              ),
            ),
          if (note != null) ...[const SizedBox(height: 8), JwNote(note)],
        ],
      ),
    );
  }
}
