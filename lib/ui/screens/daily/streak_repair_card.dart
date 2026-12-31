import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/repositories.dart';
import '../../../platform/ads/ad_service.dart';
import '../../../platform/analytics/analytics_service.dart';
import '../../../state/app_providers.dart';
import '../../../state/data_providers.dart';
import '../../../state/entitlement_providers.dart' show entitlementProvider;
import '../../../state/platform_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/reward_toast.dart';
import '../../widgets/widgets.dart';

/// Non-null while yesterday's missed daily can be bridged with a rewarded ad.
final streakRepairOfferProvider = StreamProvider.autoDispose<StreakRepairOffer?>((ref) async* {
  final repo = await ref.watch(dailyRepositoryProvider.future);
  yield* repo.watchRepairOffer();
});

/// "Keep your N-day streak? Watch a short video" (shown only with an offer).
class StreakRepairCard extends ConsumerStatefulWidget {
  const StreakRepairCard({super.key});

  @override
  ConsumerState<StreakRepairCard> createState() => _StreakRepairCardState();
}

class _StreakRepairCardState extends ConsumerState<StreakRepairCard> {
  bool _busy = false;

  /// SharedPreferences: the missed date whose `streak_lost` was logged, so
  /// the offer is counted once per broken streak, not once per visit.
  static const _loggedKey = 'streak_lost_logged';

  @override
  void initState() {
    super.initState();
    ref.listenManual(streakRepairOfferProvider, (_, next) => _offerSeen(next.value), fireImmediately: true);
  }

  void _offerSeen(StreakRepairOffer? offer) {
    if (offer == null) return;
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getString(_loggedKey) == offer.missedDate) return;
    unawaited(prefs.setString(_loggedKey, offer.missedDate));
    final analytics = ref.read(analyticsProvider);
    unawaited(analytics.log(AnalyticsEvents.streakLost, {'streak': offer.lostStreak}));
    unawaited(analytics.log(AnalyticsEvents.rewardOffer, {'kind': 'streak_repair', 'result': 'shown'}));
  }

  Future<void> _watch(StreakRepairOffer offer) async {
    if (_busy) return;
    setState(() => _busy = true);
    final l = AppLocalizations.of(context);
    var repaired = false;
    // Read before the video: leaving the screen must not lose the repair.
    final analytics = ref.read(analyticsProvider);
    final ads = ref.read(adServiceProvider);
    final crash = ref.read(crashReporterProvider);
    final haptics = ref.read(hapticsProvider);
    final repository = ref.read(dailyRepositoryProvider.future);
    final plus = ads.plus;
    var result = RewardResult.unavailable;
    try {
      try {
        result = await ads.showRewarded(RewardedPlacement.streakRepair);
      } catch (e, st) {
        crash.recordNonFatal(e, st, reason: 'ad_streak_repair_throw');
      }
      unawaited(
        analytics.log(AnalyticsEvents.rewardOffer, {
          'kind': 'streak_repair',
          'result': result.granted ? (plus ? 'plus' : 'accepted') : 'unavailable',
        }),
      );
      if (result.granted) {
        final repo = await repository;
        repaired = await repo.repairStreak();
        if (repaired) {
          unawaited(analytics.log(AnalyticsEvents.streakRepaired, {'restored_streak': offer.restoredStreak}));
          haptics.success();
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (repaired) {
      showJwToast(context, l.dailyRepairDone(offer.restoredStreak), icon: JwIcons.flame);
    } else {
      // Paid out but nothing left to mend (the day rolled over meanwhile).
      showRewardToast(
        context,
        result.granted ? RewardResult.notApplied : result,
        closedEarly: l.dailyRepairFailed,
        notApplied: l.dailyRepairFailed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final offer = ref.watch(streakRepairOfferProvider).value;
    // Folds away once the streak is mended, while the day's bead fills below.
    return JwReveal(child: offer == null ? null : _card(context, offer));
  }

  Widget _card(BuildContext context, StreakRepairOffer offer) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    // Jadewell Plus bridges it without a video (same rules otherwise).
    final plus = ref.watch(entitlementProvider).plus || ref.watch(adServiceProvider).plus;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: JwPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const JwDisc(icon: JwIcons.flame),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.dailyRepairTitle(offer.restoredStreak), style: jw.text.title),
                      const SizedBox(height: 2),
                      Text(
                        plus ? l.dailyRepairPlusBody : l.dailyRepairBody,
                        style: jw.text.callout.copyWith(color: jw.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            JwButton.primary(
              key: const ValueKey('streak-repair-watch'),
              label: plus ? l.dailyRepairPlusAction : l.dailyRepairAction,
              icon: plus ? JwIcons.sparkle : JwIcons.video,
              small: true,
              expand: true,
              busy: _busy,
              onHaptic: ref.read(hapticsProvider).selection,
              onPressed: () => _watch(offer),
            ),
          ],
        ),
      ),
    );
  }
}
