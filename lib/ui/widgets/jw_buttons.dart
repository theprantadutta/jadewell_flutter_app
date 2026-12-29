import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show CircularProgressIndicator;

import '../theme/clay.dart';
import '../theme/jw_theme.dart';
import '../theme/jw_tokens.dart';
import 'clay_pressable.dart';
import 'jw_feedback.dart';
import 'jw_icon.dart';
import 'reduce_motion.dart';

enum JwButtonVariant {
  /// The one main action: solid jade, trailing icon.
  primary,

  /// A quieter action beside others: a floating panel, leading icon.
  secondary,

  /// Text only: the way out.
  tertiary,
}

/// The app's button. Primary 56 tall (44 when [small]), radius 26, with its
/// icon after the label (an arrow unless [icon] says otherwise); secondary 50
/// tall on a panel with a leading icon; tertiary is bold text alone.
///
/// [busy] turns the icon into a spinner and ignores taps while work runs.
/// [danger] colours a destructive primary.
class JwButton extends StatelessWidget {
  const JwButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = JwButtonVariant.primary,
    this.icon,
    this.small = false,
    this.expand = false,
    this.busy = false,
    this.danger = false,
    this.done,
    this.onHaptic,
    this.semanticLabel,
    this.reduceMotion,
  });

  const JwButton.primary({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.small = false,
    this.expand = false,
    this.busy = false,
    this.danger = false,
    this.onHaptic,
    this.semanticLabel,
    this.reduceMotion,
  }) : variant = JwButtonVariant.primary,
       done = null;

  const JwButton.secondary({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.small = false,
    this.expand = false,
    this.busy = false,
    this.done,
    this.onHaptic,
    this.semanticLabel,
    this.reduceMotion,
  }) : variant = JwButtonVariant.secondary,
       danger = false;

  const JwButton.tertiary({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.small = false,
    this.expand = false,
    this.busy = false,
    this.danger = false,
    this.onHaptic,
    this.semanticLabel,
    this.reduceMotion,
  }) : variant = JwButtonVariant.tertiary,
       done = null;

  final String label;
  final VoidCallback? onPressed;
  final JwButtonVariant variant;

  /// A [JwIcons] name.
  final String? icon;
  final bool small;

  /// Stretch to the available width.
  final bool expand;
  final bool busy;
  final bool danger;

  /// For actions that finish in place (Copy): true swaps the label for a
  /// drawn check at the same width. Null: the button never does this.
  final bool? done;
  final VoidCallback? onHaptic;
  final String? semanticLabel;
  final bool? reduceMotion;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final primary = variant == JwButtonVariant.primary;
    final fg = switch (variant) {
      JwButtonVariant.primary => danger ? jw.onDanger : jw.onAccent,
      _ => danger ? jw.danger : jw.textPrimary,
    };
    final height = switch (variant) {
      JwButtonVariant.primary => small ? 44.0 : 56.0,
      JwButtonVariant.secondary => small ? 44.0 : 50.0,
      JwButtonVariant.tertiary => 48.0,
    };
    final style = jw.text.button.copyWith(
      color: fg,
      fontSize: small ? 15 : (primary ? 18 : (variant == JwButtonVariant.secondary ? 16 : 17)),
    );
    final glyph = primary && !small ? (icon ?? JwIcons.arrow) : icon;
    final iconSize = small ? 17.0 : (primary ? 22.0 : 18.0);
    final reduce = JwReduceMotion.of(context, reduceMotion);
    // Motion: a label is instant; the icon shrinks away as the spinner grows
    // in when work starts, and back when it ends (180 ms). Reduce motion: a
    // cut.
    final mark = glyph == null && !busy
        ? null
        : AnimatedSwitcher(
            duration: reduce ? Duration.zero : JwMotion.quick,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(scale: Tween(begin: 0.6, end: 1.0).animate(animation), child: child),
            ),
            child: busy
                ? JwSpinner(key: const ValueKey('busy'), size: iconSize, color: fg)
                : JwIcon(glyph!, key: ValueKey(glyph), size: iconSize, color: fg),
          );
    Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!primary && mark != null) ...[mark, const SizedBox(width: 8)],
        // Shrink a label that doesn't fit (narrow dialogs, long
        // translations) rather than cutting it off.
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: style, maxLines: 1),
          ),
        ),
        if (primary && mark != null) ...[const SizedBox(width: 10), mark],
      ],
    );
    if (done case final done?) {
      content = Stack(
        alignment: Alignment.center,
        children: [
          // The label clears out first, so the check never draws over it.
          AnimatedOpacity(
            opacity: done ? 0 : 1,
            duration: reduce ? Duration.zero : (done ? const Duration(milliseconds: 60) : JwMotion.quick),
            child: content,
          ),
          JwDrawnCheck(on: done, size: small ? 20 : 24, color: fg),
        ],
      );
    }
    final onTap = busy ? null : onPressed;
    final decoration = switch (variant) {
      JwButtonVariant.primary => jw.clay(ClayLevel.flat, color: danger ? jw.danger : jw.accent, radius: JwRadius.xl),
      JwButtonVariant.secondary => jw.panelBox(),
      JwButtonVariant.tertiary => jw.clay(ClayLevel.flat, color: JwBase.transparent, radius: JwRadius.xl),
    };
    return ClayPressable(
      decoration: decoration,
      inkColor: primary ? fg.withValues(alpha: 0.12) : null,
      onTap: onTap,
      onHaptic: onHaptic,
      semanticLabel: semanticLabel ?? label,
      reduceMotion: reduceMotion,
      dimWhenDisabled: !busy,
      height: height,
      width: expand ? double.infinity : null,
      padding: EdgeInsets.symmetric(horizontal: expand ? 14 : (small ? 18 : 30)),
      child: Center(widthFactor: 1, child: content),
    );
  }
}

/// A round floating icon button (43 in headers, 46 on the board).
class JwIconButton extends StatelessWidget {
  const JwIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    this.onPressed,
    this.onHaptic,
    this.size = 43,
    this.iconSize = 22,
    this.color,
    this.reduceMotion,
  });

  final String icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final VoidCallback? onHaptic;
  final double size;
  final double iconSize;
  final Color? color;
  final bool? reduceMotion;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return ClayPressable(
      decoration: jw.clay(ClayLevel.flat),
      onTap: onPressed,
      onHaptic: onHaptic,
      semanticLabel: semanticLabel,
      reduceMotion: reduceMotion,
      pressedScale: 0.92,
      width: size,
      height: size,
      child: Center(
        child: JwIcon(icon, size: iconSize, color: color ?? jw.textPrimary),
      ),
    );
  }
}

/// A small underlined text link (legal links, "Get Plus · No videos").
class JwLink extends StatelessWidget {
  const JwLink({super.key, required this.label, required this.onPressed, this.muted = false});

  final String label;
  final VoidCallback? onPressed;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final color = muted ? jw.textMuted : jw.accent;
    return Semantics(
      link: true,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: JwPressFade(
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kJwMinHitTarget),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: jw.text.callout.copyWith(
                color: color,
                decoration: TextDecoration.underline,
                decorationColor: color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small spinner for a row or button whose work is running.
class JwSpinner extends StatelessWidget {
  const JwSpinner({super.key, this.size = 20, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CircularProgressIndicator(strokeWidth: size * 0.11, color: color ?? context.jw.accent),
  );
}
