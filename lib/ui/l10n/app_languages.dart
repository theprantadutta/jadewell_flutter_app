import 'package:flutter/widgets.dart';

import 'generated/app_localizations.dart';

/// Every language the app is translated into (`app_<code>.arb`), with its own
/// name for itself, in the order Settings → Language lists them. The names
/// are never translated, so a player can always find their way back.
const Map<String, String> appLanguages = {
  'en': 'English',
  'id': 'Bahasa Indonesia',
  'de': 'Deutsch',
  'es': 'Español',
  'fr': 'Français',
  'it': 'Italiano',
  'pl': 'Polski',
  'pt': 'Português',
  'tr': 'Türkçe',
  'ru': 'Русский',
  'ar': 'العربية',
  'bn': 'বাংলা',
  'hi': 'हिन्दी',
  'ja': '日本語',
  'ko': '한국어',
};

/// The player's [chosen] language as a locale, or null to follow the device
/// (nothing chosen, or a code this version doesn't have).
Locale? chosenLocale(String? chosen) => appLanguages.containsKey(chosen) ? Locale(chosen!) : null;

/// The language to use outside the widget tree (notifications): the player's
/// [chosen] one, else the first of the [device]'s languages the app has, else
/// English. The same answer MaterialApp gives inside it.
Locale resolveAppLocale(String? chosen, List<Locale> device) =>
    chosenLocale(chosen) ?? basicLocaleListResolution(device, AppLocalizations.supportedLocales);
