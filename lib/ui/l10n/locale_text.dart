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
