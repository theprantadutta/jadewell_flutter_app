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
import '../../components/components.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/clay.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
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
    final messenger = ScaffoldMessenger.maybeOf(context);
    final warning = context.jw.warning;
    var repaired = false;
    final analytics = ref.read(analyticsProvider);
    final plus = ref.read(adServiceProvider).plus;
    try {
      var rewarded = false;
      try {
        rewarded = await ref.read(adServiceProvider).showRewarded(RewardedPlacement.streakRepair);
      } catch (e, st) {
        ref.read(crashReporterProvider).recordNonFatal(e, st, reason: 'ad_streak_repair_throw');
      }
      unawaited(analytics.log(AnalyticsEvents.rewardOffer, {
        'kind': 'streak_repair',
        'result': rewarded ? (plus ? 'plus' : 'accepted') : 'unavailable',
      }));
      if (rewarded) {
        final repo = await ref.read(dailyRepositoryProvider.future);
        repaired = await repo.repairStreak();
        if (repaired) {
          unawaited(analytics.log(AnalyticsEvents.streakRepaired, {'restored_streak': offer.restoredStreak}));
          ref.read(hapticsProvider).success();
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: JwToast(
                message: repaired ? l.dailyRepairDone(offer.restoredStreak) : l.dailyRepairFailed,
                beadColor: repaired ? null : warning,
              ),
            ),
          ),
          backgroundColor: JwBase.transparent,
          elevation: 0,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 2400),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final offer = ref.watch(streakRepairOfferProvider).value;
    if (offer == null) return const SizedBox.shrink();
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    // Jadewell Plus bridges it without a video (same rules otherwise).
    final plus = ref.watch(entitlementProvider).plus || ref.watch(adServiceProvider).plus;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: DecoratedBox(
        decoration: jw.clay(ClayLevel.raised, radius: 24),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 14, 14),
          child: Row(
            children: [
              // Coral = streaks, yellow = rewards (DESIGN_SYSTEM §4).
              const JwIconWell(icon: JwIcons.flame, fill: JwFill.coral, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.dailyRepairTitle(offer.restoredStreak),
                      style: jw.text.body.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      plus ? l.dailyRepairPlusBody : l.dailyRepairBody,
                      style: jw.text.caption.copyWith(fontSize: 13.5, fontWeight: FontWeight.w400),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              PrimaryButton(
                key: const ValueKey('streak-repair-watch'),
                label: plus ? l.dailyRepairPlusAction : l.dailyRepairAction,
                icon: plus ? JwIcons.sparkle : JwIcons.video,
                fill: JwFill.yellow,
                height: 42,
                onHaptic: ref.read(hapticsProvider).selection,
                onPressed: _busy ? null : () => _watch(offer),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
