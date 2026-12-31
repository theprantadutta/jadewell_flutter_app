import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../platform/analytics/analytics_service.dart';
import '../../../state/data_providers.dart';
import '../../../state/platform_providers.dart';
import '../../l10n/app_languages.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/widgets.dart';
import 'screen_chrome.dart';

/// Settings → Language: the device's language, or one of [appLanguages]. A
/// tap applies at once, so the page itself shows the result; it stays open
/// so a wrong tap is easy to undo.
class LanguageScreen extends ConsumerWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final haptic = ref.watch(hapticsProvider).selection;
    final saved = ref.watch(settingsProvider.select((s) => s.value?.language));
    final current = chosenLocale(saved)?.languageCode;

    void pick(String? code) {
      if (code == current) return;
      unawaited(ref.read(settingsProvider.notifier).change((s) => s.copyWith(language: () => code)));
      unawaited(
        ref.read(analyticsProvider).log(AnalyticsEvents.settingsChanged, {
          'setting': 'language',
          'setting_value': code ?? 'system',
        }),
      );
    }

    Widget row(String? code, String name) => Semantics(
      selected: code == current,
      child: JwListRow(
        key: ValueKey('language-${code ?? 'system'}'),
        title: name,
        trailing: code == current ? JwIcon(JwIcons.check, size: 20, color: context.jw.accent) : null,
        onHaptic: haptic,
        onTap: () => pick(code),
      ),
    );

    return JwPage(
      title: l.settingsLanguage,
      onHaptic: haptic,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          JwPage.listSide(context),
          18,
          JwPage.listSide(context),
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JwListGroup(children: [row(null, l.settingsLanguageSystem)]),
            const SizedBox(height: 14),
            JwListGroup(children: [for (final MapEntry(:key, :value) in appLanguages.entries) row(key, value)]),
          ],
        ),
      ),
    );
  }
}
