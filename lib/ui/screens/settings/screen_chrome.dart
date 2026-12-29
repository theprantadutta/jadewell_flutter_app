import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../router.dart';
import '../../theme/clay.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/widgets.dart';
import '../home/layout_labels.dart';

// Shared chrome for every page that isn't the board or home: the frame with
// its header, text fields, toasts and small formatters.

/// Page header: a round back (or close) button, the centred title and an
/// optional round action.
class JwHeader extends StatelessWidget {
  const JwHeader({super.key, this.title, this.close = false, this.trailing, this.onBack, this.onHaptic, this.backKey});

  final String? title;
  final Key? backKey;

  /// Close (×) instead of back.
  final bool close;

  /// Usually a [JwIconButton].
  final Widget? trailing;
  final VoidCallback? onBack;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final l = MaterialLocalizations.of(context);
    return Padding(
      // The buttons' 48 pt targets reach 2.5 pt past their 43 pt faces.
      padding: const EdgeInsets.fromLTRB(19.5, 8, 19.5, 0),
      child: Row(
        children: [
          JwIconButton(
            key: backKey,
            icon: close ? JwIcons.x : JwIcons.back,
            semanticLabel: close ? l.closeButtonTooltip : l.backButtonTooltip,
            onHaptic: onHaptic,
            onPressed: onBack ?? () => JwPage.defaultBack(context),
          ),
          Expanded(
            child: title == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Semantics(
                      header: true,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(title!, maxLines: 1, style: context.jw.text.h2),
                      ),
                    ),
                  ),
          ),
          trailing ?? const SizedBox(width: kJwMinHitTarget),
        ],
      ),
    );
  }
}

/// Page frame: the pond, safe area, a [JwHeader], then [child] in a centred
/// column that stays readable on tablets.
class JwPage extends StatelessWidget {
  const JwPage({
    super.key,
    required this.title,
    required this.child,
    this.close = false,
    this.trailing,
    this.onBack,
    this.onHaptic,
    this.scrollFade = true,
    this.decor = PondDecor.page,
    this.bottom,
    this.backKey,
  });

  final Key? backKey;
  final String? title;
  final Widget child;
  final bool close;
  final Widget? trailing;
  final VoidCallback? onBack;
  final VoidCallback? onHaptic;

  /// Fade [child]'s scrollable under the header. Off for pages whose list
  /// sits below other fixed content (tabs) and fades there itself.
  final bool scrollFade;
  final PondDecor decor;

  /// Fixed under [child] (a page's main button).
  final Widget? bottom;

  static void defaultBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: jw.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: jw.surface,
        body: PondBackground(
          decor: decor,
          child: DefaultTextStyle(
            style: jw.text.body,
            child: SafeArea(
              bottom: false,
              child: JwContentWidth(
                maxWidth: 640,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    JwHeader(
                      title: title,
                      close: close,
                      trailing: trailing,
                      onBack: onBack,
                      onHaptic: onHaptic,
                      backKey: backKey,
                    ),
                    // Content scrolling up fades under the header instead of
                    // being cut off at its edge.
                    Expanded(child: scrollFade ? JwScrollFade(top: 22, child: child) : child),
                    ?bottom,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A text field on its own outlined panel, 56 tall, with a small label above.
class JwTextField extends StatelessWidget {
  const JwTextField({
    super.key,
    required this.controller,
    required this.hint,
    this.label,
    this.obscure = false,
    this.mono = false,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.autofocus = false,
    this.errorText,
    this.maxLength,
    this.trailing,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String hint;
  final String? label;
  final bool obscure;
  final bool mono;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final bool autofocus;
  final String? errorText;
  final int? maxLength;
  final Widget? trailing;

  /// False shows the value read-only (e.g. a locked username).
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    final style = mono ? jw.text.numM.copyWith(fontSize: 18, letterSpacing: 1.2) : jw.text.body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null)
          Padding(padding: const EdgeInsetsDirectional.only(start: 2, bottom: 8), child: JwTag(label!)),
        DecoratedBox(
          decoration: jw.clay(ClayLevel.sunken, radius: JwRadius.md),
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      enabled: enabled,
                      obscureText: obscure,
                      keyboardType: keyboardType,
                      textCapitalization: textCapitalization,
                      autofillHints: autofillHints,
                      inputFormatters: inputFormatters,
                      onChanged: onChanged,
                      onSubmitted: onSubmitted,
                      textInputAction: textInputAction,
                      autofocus: autofocus,
                      autocorrect: false,
                      enableSuggestions: !obscure,
                      maxLength: maxLength,
                      cursorColor: jw.accent,
                      // Codes, usernames, emails and passwords are Latin:
                      // typed left to right in every locale.
                      textDirection: mono || obscure || keyboardType == TextInputType.emailAddress
                          ? TextDirection.ltr
                          : null,
                      style: style,
                      decoration: InputDecoration.collapsed(
                        hintText: hint,
                        hintStyle: style.copyWith(color: jw.textMuted),
                      ).copyWith(counterText: ''),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          ),
        ),
        JwResize(
          duration: JwMotion.quick,
          child: errorText == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsetsDirectional.only(start: 6, top: 6),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(errorText!, style: jw.text.caption.copyWith(color: jw.danger)),
                  ),
                ),
        ),
      ],
    );
  }
}

/// A friendly card for offline / not-available-yet states, with a retry.
class JwNoticeCard extends StatelessWidget {
  const JwNoticeCard({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
    this.busy = false,
    this.onHaptic,
  });

  final String icon;

  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool busy;
  final VoidCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return DecoratedBox(
      decoration: jw.panelBox(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                JwDisc(icon: icon),
                const SizedBox(width: 14),
                Expanded(child: Text(title, style: jw.text.title)),
              ],
            ),
            const SizedBox(height: 10),
            Text(body, style: jw.text.body.copyWith(color: jw.textMuted)),
            if (actionLabel != null) ...[
              const SizedBox(height: 14),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: JwButton.secondary(
                  label: actionLabel!,
                  icon: JwIcons.replay,
                  small: true,
                  onHaptic: onHaptic,
                  busy: busy,
                  onPressed: onAction,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

OverlayEntry? _toastEntry;

/// A toast above the bottom safe area for ~2.4 s.
void showJwToast(BuildContext context, String message, {String? icon}) {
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
  const _ToastHost({required this.message, required this.onDone, this.icon});

  final String message;
  final String? icon;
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
    _timer = Timer(const Duration(milliseconds: 2400), () {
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
    final bottom = MediaQuery.paddingOf(context).bottom + 28;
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
                // Long names shrink rather than overflow the 40 pt pill.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: JwToast(message: widget.message, icon: widget.icon),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---- formatting ----

/// `m:ss` (or `h:mm:ss` past an hour), for leaderboard times.
String formatClock(int ms) {
  final total = ms ~/ 1000;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// Parses `#RRGGBB`; null when absent or malformed.
Color? parseHexColor(String? hex) => JwBase.fromHex(hex);
