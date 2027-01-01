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
    this.subtitleOneLine = false,
    this.subtitleShort,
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

  /// Keeps the [subtitle] on one line, a little smaller when it has to be, so
  /// the row's height never changes with it (a countdown).
  final bool subtitleOneLine;

  /// Replaces a one-line [subtitle] that would have to get much smaller to fit.
  final String? subtitleShort;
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
    final texts = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.title, style: titleStyle),
        if (widget.subtitle != null) ...[
          const SizedBox(height: 2),
          if (widget.subtitleOneLine)
            _oneLine(
              jw.text.callout.copyWith(
                color: jw.textMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            )
          else
            Text(widget.subtitle!, style: jw.text.callout.copyWith(color: jw.textMuted)),
        ],
      ],
    );
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Row(
          children: [
            if (leading != null) ...[leading, const SizedBox(width: 12)],
            Expanded(
              child: widget.value == null
                  ? texts
                  : LayoutBuilder(builder: (context, box) => _withValue(context, texts, titleStyle, box.maxWidth)),
            ),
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

  Widget _oneLine(TextStyle style) {
    const smallest = 0.85;
    return LayoutBuilder(
      builder: (context, box) {
        final short = widget.subtitleShort;
        final tight = short != null && _measure(context, widget.subtitle!, style).line * smallest > box.maxWidth;
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(tight ? short : widget.subtitle!, maxLines: 1, style: style),
        );
      },
    );
  }

  /// [texts], then the value: up to 150 wide, less when the title's longest
  /// word needs the room, so a long value (an email) ends in "…" instead of
  /// breaking the title in the middle of a word. With hardly any room left the
  /// value goes under the title.
  Widget _withValue(BuildContext context, Widget texts, TextStyle titleStyle, double width) {
    const gap = 12.0, minValue = 48.0;
    final valueStyle = context.jw.text.numM;
    final room = width - gap - _measure(context, widget.title, titleStyle).word;
    final under = room < minValue && room < _measure(context, widget.value!, valueStyle).line;
    final value = Text(
      widget.value!,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: under ? TextAlign.start : TextAlign.end,
      style: valueStyle,
    );
    if (under) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [texts, value],
      );
    }
    return Row(
      children: [
        // The title takes the rest, so a short value sits at the edge.
        Expanded(child: texts),
        const SizedBox(width: gap),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: room.clamp(0, 150)),
          child: value,
        ),
      ],
    );
  }

  /// The widths of [text]'s longest word and of all of it on one line.
  static ({double word, double line}) _measure(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout();
    final widths = (word: painter.minIntrinsicWidth.ceilToDouble(), line: painter.maxIntrinsicWidth.ceilToDouble());
    painter.dispose();
    return widths;
  }

  void _tap() {
    widget.onHaptic?.call();
    widget.onTap?.call();
  }
}
