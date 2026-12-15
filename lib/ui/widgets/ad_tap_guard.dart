import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../platform/ads/ad_activity.dart';

/// Holds taps on [child] around the app's full-screen ads, so no tap meant
/// for the screen lands on an ad and no tap meant for an ad's close button
/// lands on the screen (AdMob counts both as invalid clicks):
///
/// * while an automatic ad is [AdPhase.imminent] or [AdPhase.showing];
/// * for [kAdTapGuard] after any full-screen ad is dismissed.
///
/// [boardScreen] marks the game screen: while it is mounted the ad service
/// never shows an app open ad.
class AdTapGuard extends StatefulWidget {
  const AdTapGuard({
    super.key,
    required this.child,
    this.activity,
    this.boardScreen = false,
    this.onChanged,
    this.maxImminent = const Duration(seconds: 3),
  });

  final Widget child;

  /// Defaults to [AdActivity.instance].
  final AdActivity? activity;
  final bool boardScreen;

  /// Called with true when taps start being held, false when they are
  /// released again.
  final ValueChanged<bool>? onChanged;

  /// Safety net: an [AdPhase.imminent] that never turns into an ad on
  /// screen stops holding taps after this long.
  final Duration maxImminent;

  @override
  State<AdTapGuard> createState() => AdTapGuardState();
}

class AdTapGuardState extends State<AdTapGuard> {
  late AdActivity _activity;
  late int _dismissals;
  Timer? _after;
  Timer? _imminentLimit;
  bool _imminentExpired = false;
  bool _holding = false;

  /// Whether taps are held right now.
  bool get holding => _holding;

  @override
  void initState() {
    super.initState();
    _activity = widget.activity ?? AdActivity.instance;
    _dismissals = _activity.dismissals;
    _activity.addListener(_onActivity);
    if (widget.boardScreen) _activity.boardScreenEntered();
    _holding = _compute();
    _armImminentLimit();
  }

  @override
  void dispose() {
    _activity.removeListener(_onActivity);
    if (widget.boardScreen) _activity.boardScreenLeft();
    _after?.cancel();
    _imminentLimit?.cancel();
    super.dispose();
  }

  bool _compute() {
    if (_after != null) return true;
    return switch (_activity.phase) {
      AdPhase.showing => true,
      AdPhase.imminent => !_imminentExpired,
      _ => false,
    };
  }

  void _armImminentLimit() {
    if (_activity.phase != AdPhase.imminent) {
      _imminentLimit?.cancel();
      _imminentLimit = null;
      _imminentExpired = false;
      return;
    }
    _imminentLimit ??= Timer(widget.maxImminent, () {
      _imminentExpired = true;
      _update();
    });
  }

  void _onActivity() {
    if (_activity.dismissals != _dismissals) {
      _dismissals = _activity.dismissals;
      _after?.cancel();
      _after = Timer(kAdTapGuard, () {
        _after = null;
        _update();
      });
    }
    _armImminentLimit();
    _update();
  }

  void _update() {
    if (!mounted) return;
    final next = _compute();
    if (next == _holding) return;
    setState(() => _holding = next);
    widget.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) => AbsorbPointer(absorbing: _holding, child: widget.child);
}
