import 'package:flutter/widgets.dart';

import '../l10n/locale_text.dart';
import '../theme/clay.dart';
import '../theme/jw_theme.dart';
import '../theme/jw_tokens.dart';
import 'jw_icon.dart';

/// A small tracked, upper-cased label over a title ("DAILY PUZZLE").
class JwTag extends StatelessWidget {
  const JwTag(this.text, {super.key, this.color, this.textAlign, this.maxLines = 1});

  final String text;
  final Color? color;
  final TextAlign? textAlign;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text(
    upperCaseFor(context, text),
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    textAlign: textAlign,
    semanticsLabel: text,
    style: context.jw.text.eyebrow.copyWith(color: color),
  );
}

/// The round tinted well that holds an icon (or an initial) in lists and
/// dialogs. [color] tints a destructive or special one.
class JwDisc extends StatelessWidget {
  const JwDisc({super.key, this.icon, this.child, this.size = 40, this.color, this.fill, this.semanticLabel})
    : assert(icon != null || child != null, 'Pass an icon or a child');

  /// A [JwIcons] name.
  final String? icon;
  final Widget? child;
  final double size;

  /// Icon ink; the well becomes a pale wash of it.
  final Color? color;

  /// A solid well instead (podium places, player colours).
  final JwFill? fill;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final tint = color;
    final solid = fill;
    final ink = solid != null ? jw.onFill(solid) : tint ?? jw.textPrimary;
    final well = solid != null ? jw.fillColor(solid) : tint?.withValues(alpha: 0.14) ?? jw.disc;
    final disc = DecoratedBox(
      decoration: BoxDecoration(color: well, shape: BoxShape.circle),
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: child == null
              ? JwIcon(icon!, size: size * 0.55, color: ink)
              : DefaultTextStyle.merge(
                  style: TextStyle(color: ink),
                  child: child!,
                ),
        ),
      ),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: disc);
    return Semantics(label: semanticLabel, excludeSemantics: true, child: disc);
  }
}

/// One reading inside a [JwStrip]: an icon, a value and what it counts.
class JwReading extends StatelessWidget {
  const JwReading({super.key, this.icon, required this.value, this.label, this.valueWidget, this.semanticLabel});

  final String? icon;
  final String value;
  final String? label;

  /// Replaces the value text (an odometer).
  final Widget? valueWidget;
  final String? semanticLabel;

  static TextStyle style(JwTheme jw) => jw.text.numM.copyWith(fontSize: 15);

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return Semantics(
      label: semanticLabel ?? [value, ?label].join(' '),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[JwIcon(icon!, size: 18, color: jw.textPrimary), const SizedBox(width: 10)],
          valueWidget ?? Text(value, style: style(jw)),
          if (label != null) ...[const SizedBox(width: 5), Text(label!, style: jw.text.body.copyWith(fontSize: 15))],
        ],
      ),
    );
  }
}

/// A floating pill of [JwReading]s split by hairlines (tiles | open pairs).
class JwStrip extends StatelessWidget {
  const JwStrip({super.key, required this.children, this.height = 38});

  final List<Widget> children;
  final double height;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return DecoratedBox(
      decoration: jw.clay(ClayLevel.flat),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 17),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    child: ColoredBox(
                      color: jw.textPrimary.withValues(alpha: 0.25),
                      child: const SizedBox(width: 1, height: 15),
                    ),
                  ),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The numbers panel: 2–4 values with their names, split by hairlines.
class JwMetrics extends StatelessWidget {
  const JwMetrics({super.key, required this.items, this.flat = false, this.twoLines = false});

  /// Value, name, and optionally a widget to draw the value with.
  final List<({String value, String label, Widget? child})> items;

  /// Drop the panel (the numbers already sit on one).
  final bool flat;

  /// Break every name after its first word, so a row of them lines up.
  final bool twoLines;

  static TextStyle valueStyle(JwTheme jw) => jw.text.numL;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) ColoredBox(color: jw.textPrimary.withValues(alpha: 0.22), child: const SizedBox(width: 1)),
              Expanded(
                child: Semantics(
                  label: '${items[i].value} ${items[i].label}',
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: items[i].child ?? Text(items[i].value, maxLines: 1, style: valueStyle(jw)),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          twoLines
                              ? sentenceCaseFor(context, items[i].label).replaceFirst(' ', '\n')
                              : sentenceCaseFor(context, items[i].label),
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: jw.text.callout.copyWith(color: jw.textMuted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return flat ? row : DecoratedBox(decoration: jw.panelBox(), child: row);
  }
}
