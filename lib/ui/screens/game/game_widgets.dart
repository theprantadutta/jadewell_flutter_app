import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/clay.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/widgets.dart';

/// `m:ss` (or `h:mm:ss` from one hour) for board times.
String formatClock(int ms) {
  final total = (ms < 0 ? 0 : ms) ~/ 1000;
  final h = total ~/ 3600, m = (total ~/ 60) % 60, s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
}

/// Tabular text that rolls like an odometer when it changes (game timer and
/// counters): see [OdometerText]. Reduce motion: instant change.
class RollingText extends StatelessWidget {
  const RollingText(this.text, {super.key, required this.style, this.reduceMotion});

  final String text;
  final TextStyle style;
  final bool? reduceMotion;

  @override
  Widget build(BuildContext context) => OdometerText(text, style: style, reduceMotion: reduceMotion);
}

/// The clock pill beside the board's pause button: digits roll once per
/// second. Polls [elapsedMs] while [running]. Tapping it pauses too.
class GameTimerPill extends StatefulWidget {
  const GameTimerPill({
    super.key,
    required this.elapsedMs,
    required this.running,
    required this.onTap,
    required this.semanticLabel,
  });

  final int Function() elapsedMs;
  final bool running;
  final VoidCallback? onTap;
  final String Function(String time) semanticLabel;

  @override
  State<GameTimerPill> createState() => _GameTimerPillState();
}

class _GameTimerPillState extends State<GameTimerPill> {
  Timer? _timer;
  late String _text = formatClock(widget.elapsedMs());

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(GameTimerPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
    _refresh();
  }

  void _sync() {
    if (widget.running && _timer == null) {
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) => _refresh());
    } else if (!widget.running) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _refresh() {
    final t = formatClock(widget.elapsedMs());
    if (t != _text && mounted) setState(() => _text = t);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return ClayPressable(
      decoration: jw.clay(ClayLevel.flat, radius: 24),
      onTap: widget.onTap,
      semanticLabel: widget.semanticLabel(_text),
      height: 46,
      dimWhenDisabled: false,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          JwIcon(JwIcons.clock, size: 19, color: jw.textPrimary),
          const SizedBox(width: 7),
          RollingText(_text, style: jw.text.numM.copyWith(fontSize: 20)),
        ],
      ),
    );
  }
}

/// One of the three board tools: an icon over its name and what's left of it
/// ("Hint · 5"). [accent] marks the one most players reach for.
class GameTool extends StatelessWidget {
  const GameTool({
    super.key,
    required this.icon,
    required this.label,
    this.count,
    this.accent = false,
    this.held = false,
    this.onPressed,
    this.onHaptic,
  });

  final String icon;
  final String label;

  /// Free uses left; null shows the name alone.
  final int? count;
  final bool accent;

  /// Keep the pressed pose while its effect is on the board.
  final bool held;
  final VoidCallback? onPressed;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final fg = accent ? jw.onAccent : jw.textPrimary;
    final style = jw.text.title.copyWith(fontSize: 15, height: 1.2, color: fg);
    final l = AppLocalizations.of(context);
    return ClayPressable(
      decoration: accent
          ? jw.clay(ClayLevel.flat, color: jw.accent, radius: JwRadius.lg)
          : jw.panelBox(radius: JwRadius.lg),
      inkColor: accent ? fg.withValues(alpha: 0.14) : null,
      onTap: onPressed,
      onHaptic: onHaptic,
      held: held,
      semanticLabel: count == null ? label : l.semanticsCountLeft(label, count!),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(6, 12, 6, 13),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          JwIcon(icon, size: 25, color: fg),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            // Using one rolls the count, like the strip above the board.
            child: count == null
                ? Text(label, maxLines: 1, style: style)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$label · ', maxLines: 1, style: style),
                      RollingText('$count', style: style),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
