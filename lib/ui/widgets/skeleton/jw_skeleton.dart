import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../reduce_motion.dart';

/// Breathes every [JwSkeletonBox] below it.
///
/// Motion: one slow fade of the empty panels, 1 s each way, while content
/// loads; nothing moves. Reduce motion: still panels.
class JwSkeletonScope extends StatefulWidget {
  const JwSkeletonScope({super.key, required this.child, this.reduceMotion});

  final Widget child;
  final bool? reduceMotion;

  @override
  State<JwSkeletonScope> createState() => _JwSkeletonScopeState();
}

class _JwSkeletonScopeState extends State<JwSkeletonScope> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(vsync: this, duration: const Duration(seconds: 1));
  late final Animation<double> _opacity = Tween(
    begin: 0.8,
    end: 0.5,
  ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(JwSkeletonScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (JwReduceMotion.of(context, widget.reduceMotion)) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      unawaited(_ctrl.repeat(reverse: true));
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FadeTransition(
      opacity: _opacity,
      child: RepaintBoundary(child: widget.child),
    ),
  );
}

/// An empty floating panel standing in for content.
/// Pass [width] / [height] or let the parent size it.
class JwSkeletonBox extends StatelessWidget {
  const JwSkeletonBox({super.key, this.width, this.height, this.radius = JwRadius.xl});

  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: context.jw.panelBox(radius: radius),
    child: SizedBox(width: width, height: height),
  );
}

/// Shows [skeleton] while [loading], following MOTION_SPEC §4: nothing at all
/// for the first 120 ms (fast loads skip the skeleton), and once shown the
/// skeleton stays for at least 300 ms. When content lands it is built with
/// [builder]; wrap its parts in [JwFadeUp] for the staggered fade-up.
///
/// Motion: the content leads, rising as it arrives; the empty panels fade out
/// under it (180 ms). Reduce motion: the same fade, with nothing rising.
class JwSkeletonSwitcher extends StatefulWidget {
  const JwSkeletonSwitcher({super.key, required this.loading, required this.skeleton, required this.builder});

  final bool loading;
  final Widget skeleton;
  final WidgetBuilder builder;

  static const skipBelow = Duration(milliseconds: 120);
  static const minVisible = Duration(milliseconds: 300);

  @override
  State<JwSkeletonSwitcher> createState() => _JwSkeletonSwitcherState();
}

class _JwSkeletonSwitcherState extends State<JwSkeletonSwitcher> {
  Timer? _timer;
  DateTime? _shownAt;
  bool _showSkeleton = false;
  bool _holding = false;
  static const _skeletonKey = ValueKey('skeleton');

  @override
  void initState() {
    super.initState();
    if (widget.loading) _armSkip();
  }

  void _armSkip() {
    _timer?.cancel();
    _timer = Timer(JwSkeletonSwitcher.skipBelow, () {
      if (!mounted || !widget.loading) return;
      setState(() {
        _showSkeleton = true;
        _shownAt = DateTime.now();
      });
    });
  }

  @override
  void didUpdateWidget(JwSkeletonSwitcher old) {
    super.didUpdateWidget(old);
    if (widget.loading && !old.loading) {
      _armSkip();
    } else if (!widget.loading && old.loading) {
      _timer?.cancel();
      if (_showSkeleton && _shownAt != null) {
        final left = JwSkeletonSwitcher.minVisible - DateTime.now().difference(_shownAt!);
        if (left > Duration.zero) {
          _holding = true;
          _timer = Timer(left, () {
            if (mounted) {
              setState(() {
                _holding = false;
                _showSkeleton = false;
              });
            }
          });
          return;
        }
      }
      _showSkeleton = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final waiting = widget.loading || _holding;
    final Widget child = waiting
        ? (_showSkeleton
              ? KeyedSubtree(key: _skeletonKey, child: widget.skeleton)
              : const SizedBox.shrink(key: ValueKey('blank')))
        : KeyedSubtree(key: const ValueKey('content'), child: widget.builder(context));
    return AnimatedSwitcher(
      duration: JwMotion.quick,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        fit: StackFit.passthrough,
        children: [
          for (final p in previous)
            IgnorePointer(
              key: p.key,
              child: ExcludeSemantics(child: p),
            ),
          ?current,
        ],
      ),
      transitionBuilder: (child, animation) =>
          child.key == _skeletonKey ? FadeTransition(opacity: animation, child: child) : child,
      child: child,
    );
  }
}

/// Content arriving: 14 pt rise + fade.
///
/// Motion: the first part leads and each [index] follows 50 ms later, driven
/// by the page opening; it slows into place (400 ms). Screens open often, so
/// it stays short. Reduce motion: 150 ms fade, no travel.
class JwFadeUp extends StatefulWidget {
  const JwFadeUp({
    super.key,
    required this.child,
    this.index = 0,
    this.from = const Offset(0, 14),
    this.enabled = true,
    this.reduceMotion,
  });

  final Widget child;

  /// Stagger slot (50 ms each).
  final int index;

  /// Where it travels from (a tab's page comes from the tab's side).
  final Offset from;

  /// False shows [child] immediately (e.g. after the first show).
  final bool enabled;
  final bool? reduceMotion;

  @override
  State<JwFadeUp> createState() => _JwFadeUpState();
}

class _JwFadeUpState extends State<JwFadeUp> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(vsync: this, value: widget.enabled ? 0 : 1);
  Timer? _delay;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ctrl.value == 0 && !_ctrl.isAnimating && _delay == null) {
      final reduce = JwReduceMotion.of(context, widget.reduceMotion);
      _ctrl.duration = reduce ? const Duration(milliseconds: 150) : const Duration(milliseconds: 400);
      final wait = reduce ? Duration.zero : Duration(milliseconds: 50 * widget.index.clamp(0, 10));
      _delay = Timer(wait, () {
        if (mounted) unawaited(_ctrl.forward());
      });
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = JwReduceMotion.of(context, widget.reduceMotion);
    return AnimatedBuilder(
      animation: _ctrl,
      child: widget.child,
      builder: (context, child) {
        final t = reduce ? _ctrl.value : JwMotion.easeOutSoft.transform(_ctrl.value);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(offset: reduce ? Offset.zero : widget.from * (1 - t), child: child),
        );
      },
    );
  }
}

/// Stand-in panels in a column ([heights] top to bottom) while a page loads.
class JwSkeletonPage extends StatelessWidget {
  const JwSkeletonPage({
    super.key,
    this.heights = const [210, 58, 95, 95, 95],
    this.padding = const EdgeInsets.fromLTRB(22, 24, 22, 24),
    this.semanticLabel,
  });

  final List<double> heights;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticLabel,
    liveRegion: true,
    child: JwSkeletonScope(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final h in heights)
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: JwSkeletonBox(height: h),
              ),
          ],
        ),
      ),
    ),
  );
}
