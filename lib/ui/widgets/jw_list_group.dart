import 'package:flutter/widgets.dart';

import '../theme/jw_theme.dart';
import '../theme/jw_tokens.dart';
import 'jw_chips.dart';
import 'jw_icon.dart';
import 'reduce_motion.dart';

/// A section heading inside a page ("Feedback", "Last 7 days").
class JwSectionTitle extends StatelessWidget {
  const JwSectionTitle(this.text, {super.key, this.top = 20, this.bottom = 9, this.trailing});

  final String text;
  final double top, bottom;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(4, top, 4, bottom),
    child: Row(
      children: [
        Expanded(
          child: Semantics(header: true, child: Text(text, style: context.jw.text.h3)),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Rows on one floating panel, split by hairlines.
class JwListGroup extends StatelessWidget {
  const JwListGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return DecoratedBox(
      decoration: jw.panelBox(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(JwRadius.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) ColoredBox(color: jw.divider, child: const SizedBox(height: 1)),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// A list row: a disc, a bold title with an optional muted [subtitle], then a
/// value, a control or a chevron.
class JwListRow extends StatefulWidget {
  const JwListRow({
    super.key,
    required this.title,
    this.icon,
    this.leading,
    this.subtitle,
    this.value,
    this.trailing,
    this.chevron = false,
    this.destructive = false,
    this.onTap,
    this.onHaptic,
    this.semanticLabel,
    this.reduceMotion,
    this.below,
  });

  final String title;

  /// A [JwIcons] name for the disc.
  final String? icon;

  /// Replaces the [icon] disc (an avatar, a rank).
  final Widget? leading;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final bool chevron;

  /// Danger colour for title and icon (Delete account).
  final bool destructive;
  final VoidCallback? onTap;
  final VoidCallback? onHaptic;
  final String? semanticLabel;
  final bool? reduceMotion;

  /// Content under the row (the theme picker).
  final Widget? below;

  @override
  State<JwListRow> createState() => _JwListRowState();
}

class _JwListRowState extends State<JwListRow> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final reduce = JwReduceMotion.of(context, widget.reduceMotion);
    final titleStyle = jw.text.title.copyWith(color: widget.destructive ? jw.danger : null);
    final leading =
        widget.leading ??
        (widget.icon == null ? null : JwDisc(icon: widget.icon, color: widget.destructive ? jw.danger : null));
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Row(
          children: [
            if (leading != null) ...[leading, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.title, style: titleStyle),
                  if (widget.subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(widget.subtitle!, style: jw.text.callout.copyWith(color: jw.textMuted)),
                  ],
                ],
              ),
            ),
            if (widget.value != null) ...[
              const SizedBox(width: 12),
              // The title takes the rest, so a short value sits at the edge.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(
                  widget.value!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: jw.text.numM,
                ),
              ),
            ],
            if (widget.trailing != null) ...[const SizedBox(width: 8), widget.trailing!],
            if (widget.chevron) ...[const SizedBox(width: 8), JwIcon(JwIcons.chev, size: 17, color: jw.textPrimary)],
          ],
        ),
      ),
    );
    final content = widget.below == null
        ? row
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              row,
              Padding(padding: const EdgeInsets.fromLTRB(14, 2, 14, 14), child: widget.below),
            ],
          );
    if (widget.onTap == null) {
      return Semantics(container: true, label: widget.semanticLabel, child: content);
    }
    return Semantics(
      container: true,
      button: true,
      label: widget.semanticLabel ?? [widget.title, ?widget.subtitle, ?widget.value].join(', '),
      excludeSemantics: true,
      onTap: _tap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: _tap,
        child: AnimatedContainer(
          duration: reduce ? JwMotion.instant : JwMotion.quick,
          color: _down ? jw.pressed : jw.pressed.withValues(alpha: 0),
          child: content,
        ),
      ),
    );
  }

  void _tap() {
    widget.onHaptic?.call();
    widget.onTap?.call();
  }
}
