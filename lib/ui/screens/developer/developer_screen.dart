import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../platform/analytics/analytics_service.dart';
import '../../../state/cross_promo_providers.dart';
import '../../../state/platform_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../theme/jw_tablet_scale.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/fit_middle.dart';
import '../../widgets/skeleton/jw_skeleton.dart' show JwFadeUp;
import '../../widgets/widgets.dart';
import '../legal/legal_screen.dart' show openContactEmail;
import '../settings/screen_chrome.dart';

/// Meet the developer: who makes Jadewell, in their own words, and the ways
/// to reach them. Opened from Settings.
class DeveloperScreen extends ConsumerWidget {
  const DeveloperScreen({super.key, this.version});

  /// Goes into the feedback email.
  final String? version;

  static final website = Uri.parse('https://pranta.dev');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    final haptic = ref.watch(hapticsProvider).selection;
    final store = ref.watch(storeListingProvider);
    final portrait = JwTabletScale.isTablet(context) ? 150.0 : 124.0;

    return JwPage(
      title: l.settingsDeveloper,
      onHaptic: haptic,
      child: LayoutBuilder(
        builder: (context, box) {
          final padding = EdgeInsets.fromLTRB(22, 14, 22, 16 + MediaQuery.paddingOf(context).bottom);
          return SingleChildScrollView(
            padding: padding,
            child: FitMiddle(
              height: box.maxHeight - padding.vertical,
              minMiddle: 72,
              top: const SizedBox.shrink(),
              middle: JwFadeUp(
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: portrait, maxHeight: portrait),
                    child: const AspectRatio(aspectRatio: 1, child: _Portrait()),
                  ),
                ),
              ),
              bottom: JwFadeUp(
                index: 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    Semantics(
                      header: true,
                      // A person's name: not translated.
                      child: Text('Pranta Dutta', textAlign: TextAlign.center, style: jw.text.h1),
                    ),
                    Text(
                      l.developerRole,
                      textAlign: TextAlign.center,
                      style: jw.text.body.copyWith(color: jw.textMuted),
                    ),
                    const SizedBox(height: 14),
                    JwPanel(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(l.developerNote, style: jw.text.body),
                          const SizedBox(height: 10),
                          Text(l.developerThanks, style: jw.text.body.copyWith(color: jw.textMuted)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    JwListGroup(
                      children: [
                        JwListRow(
                          key: const ValueKey('developer-feedback'),
                          icon: JwIcons.mail,
                          title: l.developerFeedback,
                          chevron: true,
                          onHaptic: haptic,
                          onTap: () => openContactEmail(context, version: version),
                        ),
                        JwListRow(
                          key: const ValueKey('developer-website'),
                          icon: JwIcons.globe,
                          title: l.developerWebsite,
                          value: 'pranta.dev',
                          chevron: true,
                          onHaptic: haptic,
                          onTap: () => unawaited(_openWebsite(context, ref)),
                        ),
                        if (store.canOpenStoreListing)
                          JwListRow(
                            icon: JwIcons.star,
                            title: l.settingsRateApp,
                            chevron: true,
                            onHaptic: haptic,
                            onTap: () async {
                              final analytics = ref.read(analyticsProvider);
                              final ok = await store.openStoreListing();
                              unawaited(analytics.log(AnalyticsEvents.rateTap, {'result': ok ? 'opened' : 'failed'}));
                              if (!ok && context.mounted) showJwToast(context, l.settingsRateAppFailed);
                            },
                          ),
                        if (ref.watch(promotedGamesProvider).isNotEmpty)
                          JwListRow(
                            key: const ValueKey('developer-more-games'),
                            icon: JwIcons.play,
                            title: l.settingsMoreGames,
                            chevron: true,
                            onHaptic: haptic,
                            onTap: () => context.push(AppRoutes.moreGamesFrom('developer')),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openWebsite(BuildContext context, WidgetRef ref) async {
    final failed = AppLocalizations.of(context).developerWebsiteFailed;
    final ok = await ref.read(externalUrlOpenerProvider)(website);
    if (!ok && context.mounted) showJwToast(context, failed);
  }
}

/// The developer's portrait (the one on their site) in a jade ring.
class _Portrait extends StatelessWidget {
  const _Portrait();

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: jw.accent, width: 3),
        ),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: ClipOval(
            child: Image.asset(
              'assets/brand/developer.jpg',
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) => ColoredBox(color: jw.disc),
            ),
          ),
        ),
      ),
    );
  }
}
