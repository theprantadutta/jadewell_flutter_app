import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../state/platform_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router.dart';
import '../../theme/clay.dart';
import '../../theme/jw_theme.dart';
import '../../theme/jw_tokens.dart';
import '../../widgets/clay_pressable.dart' show kJwMinHitTarget;
import '../../widgets/jw_feedback.dart';
import '../../widgets/jw_toast_overlay.dart';
import '../settings/screen_chrome.dart';

/// The developer's contact address (PRIVACY.md §14, TERMS.md, REFUND.md).
const kContactEmail = 'prantadutta1997@gmail.com';

/// The same documents on the web (`legal.pranta.dev/jadewell/<doc>`).
const kLegalWebBase = 'https://legal.pranta.dev/jadewell';

/// The legal documents bundled in `assets/legal/` (identical copies are
/// served at [kLegalWebBase]).
enum LegalDoc {
  privacy('assets/legal/PRIVACY.md'),
  terms('assets/legal/TERMS.md'),
  refund('assets/legal/REFUND.md');

  const LegalDoc(this.asset);
  final String asset;

  String title(AppLocalizations l) => switch (this) {
    LegalDoc.privacy => l.legalPrivacy,
    LegalDoc.terms => l.legalTerms,
    LegalDoc.refund => l.legalRefund,
  };

  /// `privacy` / `terms` / `refund` from a route; unknown names fall back to privacy.
  static LegalDoc fromName(String? name) => LegalDoc.values.asNameMap()[name] ?? LegalDoc.privacy;
}

/// Opens [uri] outside the app (browser, mail app). When nothing can handle
/// it, copies the address instead and says so.
Future<void> openExternalLink(BuildContext context, Uri uri) async {
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Object {
    opened = false;
  }
  if (opened || !context.mounted) return;
  await Clipboard.setData(ClipboardData(text: uri.scheme == 'mailto' ? uri.path : uri.toString()));
  if (context.mounted) showJwToast(context, AppLocalizations.of(context).commonLinkCopied);
}

const _mailChannel = MethodChannel('jadewell/mail');

/// "Contact us": opens a new email to [kContactEmail] in Gmail (any mail app
/// when Gmail isn't installed). The address is never shown in the UI; when
/// nothing can send mail it is copied and a toast says so.
Future<void> openContactEmail(BuildContext context, {String? version}) async {
  final subject = 'Jadewell feedback';
  final platform = switch (defaultTargetPlatform) {
    TargetPlatform.iOS => 'iOS',
    TargetPlatform.android => 'Android',
    final p => p.name,
  };
  final body = '\n\n\n---\nJadewell ${version ?? ''} · $platform'.replaceAll('  ', ' ');
  var opened = false;
  try {
    if (defaultTargetPlatform == TargetPlatform.android) {
      opened =
          await _mailChannel.invokeMethod<bool>('compose', {'to': kContactEmail, 'subject': subject, 'body': body}) ??
          false;
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      final gmail = Uri.parse('googlegmail:///co')
          .replace(queryParameters: {'to': kContactEmail, 'subject': subject, 'body': body});
      opened = await canLaunchUrl(gmail) && await launchUrl(gmail, mode: LaunchMode.externalApplication);
    }
  } on Object {
    opened = false;
  }
  if (opened || !context.mounted) return;
  final mailto = Uri(
    scheme: 'mailto',
    path: kContactEmail,
    query: 'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
  );
  await openExternalLink(context, mailto);
}

/// Reads a bundled legal document offline, in the app's page frame.
class LegalScreen extends ConsumerStatefulWidget {
  const LegalScreen({super.key, required this.doc, this.bundle});

  final LegalDoc doc;

  /// Defaults to [rootBundle]; tests may pass their own.
  final AssetBundle? bundle;

  @override
  ConsumerState<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends ConsumerState<LegalScreen> {
  late Future<String> _source = _load();

  Future<String> _load() => (widget.bundle ?? rootBundle).loadString(widget.doc.asset);

  @override
  void didUpdateWidget(LegalScreen old) {
    super.didUpdateWidget(old);
    if (old.doc != widget.doc) _source = _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    final haptic = ref.watch(hapticsProvider).selection;
    return JwPage(
      title: widget.doc.title(l),
      onHaptic: haptic,
      child: FutureBuilder<String>(
        future: _source,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  l.legalLoadFailed,
                  textAlign: TextAlign.center,
                  style: jw.text.body.copyWith(color: jw.textMuted),
                ),
              ),
            );
          }
          if (!snap.hasData) return const SizedBox.shrink();
          // The documents are English: left to right in every locale.
          return SelectionArea(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: LegalMarkdown(source: snap.data!),
            ),
          );
        },
      ),
    );
  }
}

// ---- a small markdown renderer for our own legal files ----

/// One block of a legal document.
sealed class LegalBlock {
  const LegalBlock();
}

class LegalHeading extends LegalBlock {
  const LegalHeading(this.level, this.text);
  final int level;
  final String text;
}

class LegalParagraph extends LegalBlock {
  const LegalParagraph(this.text);
  final String text;
}

class LegalBullet extends LegalBlock {
  const LegalBullet(this.text);
  final String text;
}

/// A pipe table: [header] cells, then [rows] of cells.
class LegalTable extends LegalBlock {
  const LegalTable(this.header, this.rows);
  final List<String> header;
  final List<List<String>> rows;
}

/// Parses the subset of markdown the legal documents use: `#`/`##`/`###`
/// headings, paragraphs (two trailing spaces = line break), `- ` bullets and
/// pipe tables. Inline markup is handled when rendering.
abstract final class LegalMarkdownParser {
  static final _separatorCell = RegExp(r'^:?-+:?$');

  static List<LegalBlock> parse(String source) {
    final out = <LegalBlock>[];
    final lines = source.replaceAll('\r', '').split('\n');
    final paragraph = StringBuffer();

    void flush() {
      final text = paragraph.toString().trim();
      if (text.isNotEmpty) out.add(LegalParagraph(text));
      paragraph.clear();
    }

    List<String> cells(String line) {
      final parts = line.trim().split('|').map((c) => c.trim()).toList();
      if (parts.isNotEmpty && parts.first.isEmpty) parts.removeAt(0);
      if (parts.isNotEmpty && parts.last.isEmpty) parts.removeLast();
      return parts;
    }

    for (var i = 0; i < lines.length; i++) {
      final raw = lines[i];
      final line = raw.trim();
      if (line.isEmpty) {
        flush();
      } else if (line.startsWith('#')) {
        flush();
        final level = line.indexOf(' ');
        if (level > 0 && level <= 3 && line.substring(0, level).split('').every((c) => c == '#')) {
          out.add(LegalHeading(level, line.substring(level + 1).trim()));
        } else {
          paragraph.write('$line ');
        }
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        flush();
        out.add(LegalBullet(line.substring(2).trim()));
      } else if (line.startsWith('|')) {
        flush();
        final rows = <List<String>>[];
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          final c = cells(lines[i]);
          if (!c.every(_separatorCell.hasMatch)) rows.add(c);
          i++;
        }
        i--;
        if (rows.isNotEmpty) out.add(LegalTable(rows.first, rows.skip(1).toList()));
      } else {
        paragraph.write(raw.endsWith('  ') ? '$line\n' : '$line ');
      }
    }
    flush();
    return out;
  }
}

/// Renders [source] (see [LegalMarkdownParser]) as one scrolling panel, with
/// `**bold**`, `` `code` ``, and tappable bare URLs and email addresses.
///
/// The documents are many screens long, so blocks are built as they scroll
/// into view, and the panel has no shadow: blurring one this tall costs more
/// than a frame.
class LegalMarkdown extends StatefulWidget {
  const LegalMarkdown({super.key, required this.source});

  final String source;

  @override
  State<LegalMarkdown> createState() => _LegalMarkdownState();
}

class _LegalMarkdownState extends State<LegalMarkdown> {
  late List<LegalBlock> _blocks = _parse();

  /// Tables become one block per row, so a long one isn't built at once.
  List<LegalBlock> _parse() => [
    for (final b in LegalMarkdownParser.parse(widget.source))
      if (b is LegalTable)
        for (final row in b.rows) LegalTable(b.header, [row])
      else
        b,
  ];

  @override
  void didUpdateWidget(LegalMarkdown old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) _blocks = _parse();
  }

  @override
  Widget build(BuildContext context) {
    final jw = context.jw;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(22, 20, 22, 28 + MediaQuery.paddingOf(context).bottom),
          sliver: DecoratedSliver(
            decoration: BoxDecoration(
              color: jw.colors.panel,
              border: Border.all(color: jw.colors.panelBorder),
              borderRadius: BorderRadius.circular(JwRadius.xl),
            ),
            sliver: SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
              sliver: SliverList.builder(
                itemCount: _blocks.length,
                itemBuilder: (context, i) => _LegalBlockView(
                  _blocks[i],
                  first: i == 0,
                  last: i + 1 == _blocks.length || _blocks[i + 1] is! LegalTable,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One block; a [LegalTable] here has a single row. [last] is false for table
/// rows with another row under them.
class _LegalBlockView extends StatefulWidget {
  const _LegalBlockView(this.block, {required this.first, required this.last});

  final LegalBlock block;
  final bool first;
  final bool last;

  @override
  State<_LegalBlockView> createState() => _LegalBlockViewState();
}

class _LegalBlockViewState extends State<_LegalBlockView> {
  final List<TapGestureRecognizer> _recognizers = [];

  static final _inline = RegExp(
    r'\*\*(.+?)\*\*' // bold
    r'|`([^`]+)`' // code
    r'|(https?://[^\s<>()]+)' // bare URL
    r'|([A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,})', // email
  );

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  TextSpan _link(String label, Uri uri, TextStyle style) {
    final r = TapGestureRecognizer()..onTap = () => unawaited(openExternalLink(context, uri));
    _recognizers.add(r);
    return TextSpan(text: label, style: style, recognizer: r, semanticsLabel: label);
  }

  /// Inline spans for [text]; links keep the surrounding weight.
  List<InlineSpan> _spans(String text, TextStyle base, {bool bold = false}) {
    final jw = context.jw;
    final linkStyle = TextStyle(
      color: jw.accent,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
      decoration: TextDecoration.underline,
      decorationColor: jw.accent,
    );
    final out = <InlineSpan>[];
    var last = 0;
    for (final m in _inline.allMatches(text)) {
      if (m.start > last) out.add(TextSpan(text: text.substring(last, m.start)));
      if (m.group(1) != null) {
        out.add(
          TextSpan(
            style: const TextStyle(fontWeight: FontWeight.w700),
            children: _spans(m.group(1)!, base, bold: true),
          ),
        );
      } else if (m.group(2) != null) {
        out.add(
          TextSpan(
            text: m.group(2),
            style: jw.text.numM.copyWith(fontSize: (base.fontSize ?? 16) * 0.92, color: jw.textPrimary),
          ),
        );
      } else if (m.group(3) != null) {
        // A sentence's full stop or comma isn't part of the address.
        var url = m.group(3)!;
        var tail = '';
        while (url.isNotEmpty && '.,;:!?'.contains(url[url.length - 1])) {
          tail = url[url.length - 1] + tail;
          url = url.substring(0, url.length - 1);
        }
        out.add(_link(url, Uri.parse(url), linkStyle));
        if (tail.isNotEmpty) out.add(TextSpan(text: tail));
      } else {
        final email = m.group(4)!;
        out.add(_link(email, Uri(scheme: 'mailto', path: email), linkStyle));
      }
      last = m.end;
    }
    if (last < text.length) out.add(TextSpan(text: text.substring(last)));
    return out;
  }

  Widget _rich(String text, TextStyle style) => Text.rich(TextSpan(style: style, children: _spans(text, style)));

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final jw = context.jw;
    final body = jw.text.body.copyWith(fontSize: 15.5, height: 1.45, color: jw.textPrimary);
    final first = widget.first;
    switch (widget.block) {
      case LegalHeading(level: 1, :final text):
        return Padding(
          padding: EdgeInsets.only(top: first ? 0 : 18, bottom: 12),
          child: Semantics(header: true, child: _rich(text, jw.text.h2.copyWith(fontSize: 24, height: 1.2))),
        );
      case LegalHeading(level: 2, :final text):
        return Padding(
          padding: EdgeInsets.only(top: first ? 0 : 20, bottom: 8),
          child: Semantics(header: true, child: _rich(text, jw.text.h3.copyWith(fontSize: 19, height: 1.25))),
        );
      case LegalHeading(:final text):
        return Padding(
          padding: EdgeInsets.only(top: first ? 0 : 12, bottom: 6),
          child: Semantics(
            header: true,
            child: _rich(text, jw.text.callout.copyWith(fontSize: 16.5, fontWeight: FontWeight.w700, height: 1.3)),
          ),
        );
      case LegalParagraph(:final text):
        return Padding(padding: const EdgeInsets.only(bottom: 12), child: _rich(text, body));
      case LegalBullet(:final text):
        return Padding(
          padding: const EdgeInsets.only(bottom: 10, left: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                // Centre the dot on the first line at any text scale.
                padding: EdgeInsets.only(
                  top: MediaQuery.textScalerOf(context).scale(body.fontSize! * body.height!) / 2 - 3.5,
                  right: 12,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: jw.accent, shape: BoxShape.circle),
                  child: const SizedBox.square(dimension: 7),
                ),
              ),
              Expanded(child: _rich(text, body)),
            ],
          ),
        );
      case final LegalTable t:
        return Padding(
          padding: EdgeInsets.only(bottom: widget.last ? 20 : 8),
          child: _tableRow(t.header, t.rows.single, body),
        );
    }
  }

  /// A table row as a sunken card: the first cell as its title, the others
  /// under their column's header (fits any width, no horizontal scroll).
  Widget _tableRow(List<String> header, List<String> row, TextStyle body) {
    final jw = context.jw;
    final label = jw.text.eyebrow.copyWith(fontSize: 11.5, color: jw.textMuted);
    final cellStyle = body.copyWith(fontSize: 14.5, height: 1.4);
    return DecoratedBox(
      decoration: jw.clay(ClayLevel.flat, color: jw.disc, radius: 16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (row.isNotEmpty) _rich(row.first, cellStyle.copyWith(fontWeight: FontWeight.w700)),
            for (var c = 1; c < row.length; c++) ...[
              const SizedBox(height: 8),
              if (c < header.length) Text(header[c].toUpperCase(), style: label),
              const SizedBox(height: 2),
              _rich(row[c], cellStyle),
            ],
          ],
        ),
      ),
    );
  }
}

/// Small centred "Terms of use · Refund policy" links that open the in-app
/// [LegalScreen]s (store fine print, account screen).
class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key, required this.docs, this.onOpen, this.onHaptic, this.fontSize = 13.5});

  final List<LegalDoc> docs;

  /// Defaults to pushing `/legal/<doc>`.
  final void Function(LegalDoc doc)? onOpen;
  final VoidCallback? onHaptic;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final jw = context.jw;
    final style = jw.text.caption.copyWith(
      fontSize: fontSize,
      fontWeight: FontWeight.w600,
      color: jw.accent,
      decoration: TextDecoration.underline,
      decorationColor: jw.accent,
    );
    final children = <Widget>[];
    for (final (i, doc) in docs.indexed) {
      if (i > 0) {
        children.add(
          ExcludeSemantics(
            child: Text(
              ' · ',
              style: jw.text.caption.copyWith(fontSize: fontSize, color: jw.textMuted),
            ),
          ),
        );
      }
      children.add(
        Semantics(
          link: true,
          child: JwPressFade(
            onTap: () {
              onHaptic?.call();
              onOpen != null ? onOpen!(doc) : context.push(AppRoutes.legal(doc));
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kJwMinHitTarget),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Center(widthFactor: 1, heightFactor: 1, child: Text(doc.title(l), style: style)),
              ),
            ),
          ),
        ),
      );
    }
    return Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: children);
  }
}
