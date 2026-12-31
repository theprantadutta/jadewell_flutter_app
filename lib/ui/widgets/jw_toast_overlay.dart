import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/jw_theme.dart';
import '../theme/jw_tokens.dart';
import 'widgets.dart';

OverlayEntry? _toastEntry;

/// How long a toast that explains a problem stays up: long enough to read.
const kProblemToastHold = Duration(seconds: 4);

/// A toast above the bottom safe area, over dialogs too, for [hold]. [lift]
/// raises it clear of controls at the bottom of the screen.
void showJwToast(
  BuildContext context,
  String message, {
  String? icon,
  Duration hold = const Duration(milliseconds: 2400),
  double lift = 0,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _toastEntry?.remove();
  late OverlayEntry entry;
  final theme = Theme.of(context);
  entry = OverlayEntry(
    builder: (_) => Theme(
      data: theme,
      child: _ToastHost(
        message: message,
        icon: icon,
        hold: hold,
        lift: lift,
        onDone: () {
          if (_toastEntry == entry) _toastEntry = null;
          if (entry.mounted) entry.remove();
        },
      ),
    ),
  );
  _toastEntry = entry;
  overlay.insert(entry);
}

class _ToastHost extends StatefulWidget {
  const _ToastHost({required this.message, required this.onDone, required this.hold, required this.lift, this.icon});

  final String message;
  final String? icon;
  final Duration hold;
  final double lift;
  final VoidCallback onDone;

  @override
  State<_ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<_ToastHost> {
  bool _visible = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _visible = true);
    });
    _timer = Timer(widget.hold, () {
      if (!mounted) return;
      setState(() => _visible = false);
      _timer = Timer(JwMotion.base, widget.onDone);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = JwReduceMotion.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom + 28 + widget.lift;
    return Positioned(
      left: 16,
      right: 16,
      bottom: bottom,
      child: IgnorePointer(
        child: AnimatedSlide(
          offset: _visible || reduce ? Offset.zero : const Offset(0, 0.4),
          duration: JwMotion.base,
          curve: JwMotion.easeOutSoft,
          child: AnimatedOpacity(
            opacity: _visible ? 1 : 0,
            duration: reduce ? const Duration(milliseconds: 150) : JwMotion.quick,
            child: Center(
              child: DefaultTextStyle(
                style: context.jw.text.callout,
                // Long messages wrap instead of shrinking or being cut off.
                child: JwToast(message: widget.message, icon: widget.icon, maxLines: 6),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
