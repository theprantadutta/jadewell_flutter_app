import 'package:flutter/widgets.dart';

/// Upper-cases [text] for the UI's locale. Dart's `toUpperCase` is
/// locale-blind, so Turkish (and Azerbaijani) "i" would become "I" instead
/// of the dotted "İ" ("Geri bildirim" must read "GERİ BİLDİRİM").
String upperCaseFor(BuildContext context, String text) {
  final lang = Localizations.maybeLocaleOf(context)?.languageCode;
  if (lang == 'tr' || lang == 'az') return text.replaceAll('i', 'İ').toUpperCase();
  return text.toUpperCase();
}

/// [value] as letter spacing, or 0 for Arabic: spacing between cursive
/// glyphs breaks their joins.
double trackingFor(BuildContext context, double value) =>
    Localizations.maybeLocaleOf(context)?.languageCode == 'ar' ? 0 : value;

/// [text] with Arabic-Indic (U+0660–0669) and Extended Arabic-Indic
/// (U+06F0–06F9) digits replaced by 0–9. The app shows Western digits in
/// every language (timers, scores, codes); intl's `ar` date and number
/// formats would otherwise use Arabic-Indic ones.
String latinDigits(String text) {
  final out = StringBuffer();
  for (final r in text.runes) {
    if (r >= 0x0660 && r <= 0x0669) {
      out.writeCharCode(0x30 + r - 0x0660);
    } else if (r >= 0x06F0 && r <= 0x06F9) {
      out.writeCharCode(0x30 + r - 0x06F0);
    } else {
      out.writeCharCode(r);
    }
  }
  return out.toString();
}
