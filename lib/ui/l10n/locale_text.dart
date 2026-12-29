import 'package:flutter/widgets.dart';

/// Upper-cases [text] for the UI's locale. Dart's `toUpperCase` is
/// locale-blind, so Turkish (and Azerbaijani) "i" would become "I" instead
/// of the dotted "İ" ("Geri bildirim" must read "GERİ BİLDİRİM").
String upperCaseFor(BuildContext context, String text) {
  final lang = Localizations.maybeLocaleOf(context)?.languageCode;
  if (lang == 'tr' || lang == 'az') return text.replaceAll('i', 'İ').toUpperCase();
  return text.toUpperCase();
}

/// [text] with its first letter upper-cased for the UI's locale.
String sentenceCaseFor(BuildContext context, String text) =>
    text.isEmpty ? text : upperCaseFor(context, text.characters.first) + text.characters.skip(1).string;

/// Whether [languageCode] is written in a joined script: cursive Arabic, or
/// Bengali and Hindi, whose headline runs through the word. Letter spacing
/// breaks the joins.
bool isJoinedScript(String? languageCode) => const {'ar', 'bn', 'hi'}.contains(languageCode);

/// [value] as letter spacing, or 0 for a joined script ([isJoinedScript]).
double trackingFor(BuildContext context, double value) =>
    isJoinedScript(Localizations.maybeLocaleOf(context)?.languageCode) ? 0 : value;

/// [name] as a handle, `@name`, kept left to right: in Arabic the @ would
/// otherwise move to the other end.
String handleFor(BuildContext context, String name) =>
    Directionality.of(context) == TextDirection.rtl ? '\u2066@$name\u2069' : '@$name';

/// First digits (zeros) of the other digit sets intl can produce:
/// Arabic-Indic, Extended Arabic-Indic, Devanagari and Bengali.
const _zeros = [0x0660, 0x06F0, 0x0966, 0x09E6];

/// [text] with Arabic, Hindi and Bengali digits replaced by 0–9. The app
/// shows Western digits in every language (timers, scores, codes); intl's
/// `ar` and `bn` date and number formats would otherwise use their own.
String latinDigits(String text) {
  final out = StringBuffer();
  for (final r in text.runes) {
    final zero = _zeros.where((z) => r >= z && r <= z + 9).firstOrNull;
    out.writeCharCode(zero == null ? r : 0x30 + r - zero);
  }
  return out.toString();
}
