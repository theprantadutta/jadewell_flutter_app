import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../platform/ads/ad_service.dart' show RewardResult;
import '../../l10n/generated/app_localizations.dart';
import '../../theme/jw_theme.dart';
import '../../widgets/widgets.dart';

/// What the player chose on the pause card.
enum PauseAction { resume, restart, settings, quit }

/// Pause: the frozen time, Restart and Settings, Resume and the way out.
class PausedCard extends StatelessWidget {
  const PausedCard({super.key, required this.time, required this.meta});

  final String time;
  final String meta;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    void pop(PauseAction a) => Navigator.of(context).pop(a);
    return JwDialog(
      leading: const JwDisc(icon: JwIcons.pause),
      title: l.gamePausedEyebrow,
      body: meta,
      actions: [
        JwButton.primary(label: l.gamePausedResume, expand: true, onPressed: () => pop(PauseAction.resume)),
        JwButton.tertiary(label: l.gamePausedQuit, expand: true, onPressed: () => pop(PauseAction.quit)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(time, textAlign: TextAlign.center, style: jw.text.numXl),
          const SizedBox(height: 12),
          JwListGroup(
            children: [
              JwListRow(
                icon: JwIcons.replay,
                title: l.gamePausedRestart,
                chevron: true,
                onTap: () => pop(PauseAction.restart),
              ),
              JwListRow(
                icon: JwIcons.gear,
                title: l.gamePausedSettings,
                chevron: true,
                onTap: () => pop(PauseAction.settings),
              ),
            ],
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// What the player chose when no moves were left.
enum NoMovesAction { shuffle, undo, restart }

class NoMovesSheet extends StatelessWidget {
  const NoMovesSheet({super.key, required this.tilesLeft, required this.canUndo});

  final int tilesLeft;
  final bool canUndo;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final l = AppLocalizations.of(context);
    void pop(NoMovesAction a) => Navigator.of(context).pop(a);
    return JwDialog(
      leading: const JwDisc(icon: JwIcons.shuffle),
      title: l.gameNoMovesTitle,
      body: l.gameNoMovesBody,
      actions: [
        JwButton.primary(label: l.gameNoMovesShuffle, expand: true, onPressed: () => pop(NoMovesAction.shuffle)),
        JwButton.tertiary(
          label: l.gameNoMovesUndo,
          expand: true,
          onPressed: canUndo ? () => pop(NoMovesAction.undo) : null,
        ),
        JwButton.tertiary(label: l.gameNoMovesRestart, expand: true, onPressed: () => pop(NoMovesAction.restart)),
      ],
      child: Text(l.gameNoMovesMeta(tilesLeft), textAlign: TextAlign.center, style: jw.text.callout),
    );
  }
}

/// Shuffle confirmation with the free shuffles left. Pops `true` to shuffle.
class ShuffleConfirmDialog extends StatelessWidget {
  const ShuffleConfirmDialog({super.key, required this.tilesLeft, required this.freeLeft});

  final int tilesLeft;
  final int freeLeft;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return JwDialog(
      leading: const JwDisc(icon: JwIcons.shuffle),
      title: l.gameShuffleTitle,
      body: l.gameShuffleBody(tilesLeft),
      actions: [
        JwButton.primary(label: l.gameShuffleConfirm, expand: true, onPressed: () => Navigator.of(context).pop(true)),
        JwButton.tertiary(label: l.commonCancel, expand: true, onPressed: () => Navigator.of(context).pop(false)),
      ],
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: JwStrip(
          children: [JwReading(icon: JwIcons.shuffle, value: '$freeLeft', label: l.gameShuffleFreeLeft)],
        ),
      ),
    );
  }
}

/// "Watch a short video for another hint/shuffle?" (rewarded offer). Shows a
/// loading state while the ad plays; pops `true` when the reward was granted,
/// `false` when the video did not reward, and null for "Not now".
class RewardOfferSheet extends StatefulWidget {
  const RewardOfferSheet({
    super.key,
    required this.title,
    required this.body,
    required this.watch,
    this.icon = JwIcons.video,
    this.plusLabel,
    this.onGetPlus,
  });

  final String title;
  final String body;

  /// What the reward is ([JwIcons] name).
  final String icon;

  /// Plays the ad and applies the reward. The sheet closes with the result
  /// (null when dismissed); the caller shows it (`showRewardToast`).
  final Future<RewardResult> Function() watch;

  /// Jadewell Plus: the action button says this instead of "Watch video"
  /// (no video plays; [watch] grants at once). Null = the video offer.
  final String? plusLabel;

  /// The quiet "Get Plus · no videos" link (video offers only, while Plus
  /// is on sale). The sheet closes (declined) before it runs.
  final VoidCallback? onGetPlus;

  @override
  State<RewardOfferSheet> createState() => _RewardOfferSheetState();
}

class _RewardOfferSheetState extends State<RewardOfferSheet> {
  bool _loading = false;

  Future<void> _watch() async {
    setState(() => _loading = true);
    final ok = await widget.watch();
    if (mounted) Navigator.of(context).pop(ok);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final plus = widget.plusLabel;
    return PopScope(
      canPop: !_loading,
      child: JwDialog(
        leading: JwDisc(icon: widget.icon),
        title: widget.title,
        body: widget.body,
        actions: [
          JwButton.primary(
            label: plus ?? (_loading ? l.gameRewardLoading : l.gameRewardWatch),
            icon: plus == null ? JwIcons.video : JwIcons.sparkle,
            expand: true,
            busy: _loading,
            onPressed: _watch,
          ),
          JwButton.tertiary(
            label: l.gameRewardNotNow,
            expand: true,
            onPressed: _loading ? null : () => Navigator.of(context).pop(),
          ),
          if (widget.onGetPlus != null && plus == null)
            GetPlusLink(
              onPressed: _loading
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onGetPlus!();
                    },
            ),
        ],
      ),
    );
  }
}

/// Back / predictive back: "Leave this board?" (the board is saved).
class QuitDialog extends StatelessWidget {
  const QuitDialog({super.key, this.daily = false});

  /// The daily waits on the Daily screen, not in the collection.
  final bool daily;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return JwDialog(
      title: l.gameQuitTitle,
      body: daily ? l.gameQuitDailyBody : l.gameQuitBody,
      actions: [
        JwButton.primary(label: l.gameQuitLeave, expand: true, onPressed: () => Navigator.of(context).pop(true)),
        JwButton.tertiary(label: l.gameQuitStay, expand: true, onPressed: () => Navigator.of(context).pop(false)),
      ],
    );
  }
}

/// Intro for a rewarded interstitial (Google policy): states the reward, a
/// 5 s countdown, and Skip. Pops the [RewardResult], or null on Skip.
class RewardedIntroSheet extends StatefulWidget {
  const RewardedIntroSheet({
    super.key,
    required this.title,
    required this.body,
    required this.icon,
    required this.watch,
  });

  final String title;
  final String body;
  final String icon;

  final Future<RewardResult> Function() watch;

  @override
  State<RewardedIntroSheet> createState() => _RewardedIntroSheetState();
}

class _RewardedIntroSheetState extends State<RewardedIntroSheet> {
  static const _countdown = 5;
  int _left = _countdown;
  Timer? _timer;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_left <= 1) {
        t.cancel();
        unawaited(_watch());
      } else {
        setState(() => _left--);
      }
    });
  }

  Future<void> _watch() async {
    if (_loading) return;
    _timer?.cancel();
    setState(() => _loading = true);
    final ok = await widget.watch();
    if (mounted) Navigator.of(context).pop(ok);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // Never closed while the video loads: it would then play over whatever
    // comes next.
    return PopScope(
      canPop: !_loading,
      child: JwDialog(
        leading: JwDisc(icon: widget.icon),
        title: widget.title,
        body: widget.body,
        actions: [
          JwButton.primary(
            label: '${l.clearedHeadStartWatch} · $_left',
            icon: JwIcons.video,
            expand: true,
            busy: _loading,
            semanticLabel: '${l.clearedHeadStartWatch}, ${l.clearedHeadStartCountdown(_left)}',
            onPressed: _watch,
          ),
          JwButton.tertiary(
            label: l.clearedHeadStartSkip,
            expand: true,
            onPressed: _loading ? null : () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

/// "Get Plus · no videos": a small, quiet link under a video offer. Never
/// the primary action; it only leads to the purchase screen.
class GetPlusLink extends StatelessWidget {
  const GetPlusLink({super.key, required this.onPressed, this.label});

  final VoidCallback? onPressed;

  /// Defaults to "Get Plus · no videos".
  final String? label;

  @override
  Widget build(BuildContext context) => Center(
    child: JwLink(
      key: const ValueKey('get-plus-link'),
      label: label ?? AppLocalizations.of(context).rewardGetPlus,
      onPressed: onPressed,
    ),
  );
}
