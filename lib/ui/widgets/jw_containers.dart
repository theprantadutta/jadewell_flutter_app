import 'package:flutter/widgets.dart';

import '../art/koi_art.dart';
import '../theme/clay.dart';
import '../theme/jw_tablet_scale.dart';
import '../theme/jw_theme.dart';
import '../theme/jw_tokens.dart';
import 'jw_buttons.dart';
import 'jw_icon.dart';

/// Widest a dialog gets, so it keeps phone proportions on tablets.
const double kJwCardMaxWidth = 380;

/// A plain floating panel with room inside.
class JwPanel extends StatelessWidget {
  const JwPanel({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.semanticLabel});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final panel = DecoratedBox(
      decoration: context.jw.panelBox(),
      child: Padding(padding: padding, child: child),
    );
    if (semanticLabel == null) return panel;
    return Semantics(container: true, label: semanticLabel, child: panel);
  }
}

/// The dialog card: opaque, radius 33, centred content. Presentation (dimming
/// and motion) is `showJwModal`'s job.
class JwSheet extends StatelessWidget {
  const JwSheet({super.key, required this.child, this.semanticLabel});

  final Widget child;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    scopesRoute: true,
    explicitChildNodes: true,
    namesRoute: semanticLabel != null,
    label: semanticLabel,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 21, vertical: 12),
      child: DecoratedBox(
        decoration: context.jw.clay(ClayLevel.floating, radius: JwRadius.xxl),
        child: Padding(padding: const EdgeInsets.fromLTRB(22, 27, 22, 14), child: child),
      ),
    ),
  );
}

/// A dialog: a blossom (or [leading]), a [title], one short [body], optional
/// [child], then [actions] stacked with the main one first.
class JwDialog extends StatelessWidget {
  const JwDialog({super.key, required this.title, this.body, this.actions = const [], this.child, this.leading});

  final Widget? leading;
  final String title;
  final String? body;

  /// Main action first, then the ways out.
  final List<Widget> actions;

  /// Content between the body and the actions.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return JwSheet(
      semanticLabel: title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: leading ?? const KoiBloom()),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: jw.text.brand.copyWith(height: 1.08)),
          if (body != null) ...[const SizedBox(height: 11), JwNote(body!)],
          SizedBox(height: child == null ? 20 : 16),
          if (child != null) ...[child!, const SizedBox(height: 16)],
          ...actions,
          if (actions.isEmpty) const SizedBox(height: 6),
        ],
      ),
    );
  }
}

/// A short centred explanation under a title.
class JwNote extends StatelessWidget {
  const JwNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: JwTabletScale.isTablet(context) ? 400 : 302),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: jw.text.body.copyWith(color: jw.textMuted),
        ),
      ),
    );
  }
}

/// A brief message in a floating pill.
class JwToast extends StatelessWidget {
  const JwToast({super.key, required this.message, this.icon, this.maxLines = 1});

  final String message;

  /// Leading [JwIcons] name.
  final String? icon;

  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return Semantics(
      liveRegion: true,
      label: message,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: jw.clay(ClayLevel.floating),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 38),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 17, vertical: maxLines > 1 ? 9 : 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[JwIcon(icon!, size: 18, color: jw.textPrimary), const SizedBox(width: 10)],
                Flexible(
                  child: Text(
                    message,
                    maxLines: maxLines,
                    overflow: TextOverflow.ellipsis,
                    style: jw.text.body.copyWith(fontSize: 15),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A player's initial on a disc. [fill] or [color] gives it their colour.
class JwAvatar extends StatelessWidget {
  const JwAvatar({super.key, required this.name, this.size = 40, this.color, this.fill});

  final String name;
  final double size;

  /// A profile colour, drawn as a pale wash behind the initial.
  final Color? color;
  final JwFill? fill;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    final solid = fill;
    final well = solid != null ? jw.fillColor(solid) : color?.withValues(alpha: jw.isDark ? 0.42 : 0.3) ?? jw.disc;
    return Semantics(
      label: name,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: well, shape: BoxShape.circle),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: Text(
              initial,
              textScaler: TextScaler.noScaling,
              style: jw.text.title.copyWith(
                fontSize: size * 0.42,
                height: 1,
                color: solid == null ? null : jw.onFill(solid),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A calm full-page moment: the koi, one line that says what's going on, a
/// note and one way forward (empty lists, offline, a board that won't open).
class JwMoment extends StatelessWidget {
  const JwMoment({
    super.key,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
    this.busy = false,
    this.onHaptic,
    this.secondary,
  });

  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool busy;
  final VoidCallback? onHaptic;
  final Widget? secondary;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: ConstrainedBox(
          // The koi fill a tablet's width; on phones they leave room below.
          constraints: BoxConstraints(maxWidth: JwTabletScale.isTablet(context) ? 480 : 342),
          child: const KoiScene(),
        ),
      ),
      const SizedBox(height: 25),
      Semantics(
        header: true,
        child: Text(title, textAlign: TextAlign.center, style: context.jw.text.h1),
      ),
      const SizedBox(height: 12),
      JwNote(body),
      const SizedBox(height: 20),
      if (actionLabel != null)
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: JwButton.primary(
              label: actionLabel!,
              expand: true,
              busy: busy,
              onHaptic: onHaptic,
              onPressed: onAction,
            ),
          ),
        ),
      ?secondary,
    ],
  );
}

/// A [JwMoment] on its own page: a little above the middle, scrolling when
/// large text needs the room.
class JwMomentPage extends StatelessWidget {
  const JwMomentPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight - 36),
        child: Align(alignment: const Alignment(0, -0.4), child: child),
      ),
    ),
  );
}
