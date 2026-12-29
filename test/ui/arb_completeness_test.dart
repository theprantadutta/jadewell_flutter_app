import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/ui/l10n/app_languages.dart';

/// Every translation carries every English key, with placeholders and
/// plural/select arguments that gen-l10n can bind.
///
/// `{singular}` is the one placeholder translations may leave out: it is an
/// English singular derived from the chapter name ("Clear 1 more Creature")
/// that other languages phrase around.
const _optional = {'singular'};

/// The arguments a message uses, with their kind (`plural`, `select`, or
/// `''` for a plain `{name}`), parsed as ICU: branch bodies of a plural or
/// select are messages themselves, so their words are never mistaken for
/// placeholders.
Map<String, String> icuArguments(String message) {
  final out = <String, String>{};
  var i = 0;

  void skipSpace() {
    while (i < message.length && message[i].trim().isEmpty) {
      i++;
    }
  }

  String ident() {
    final start = i;
    while (i < message.length && RegExp(r'[A-Za-z0-9_=]').hasMatch(message[i])) {
      i++;
    }
    return message.substring(start, i);
  }

  void parseMessage({required bool nested}) {
    while (i < message.length) {
      final ch = message[i];
      if (ch == '}' && nested) return;
      if (ch != '{') {
        i++;
        continue;
      }
      i++; // {
      skipSpace();
      final name = ident();
      skipSpace();
      if (i < message.length && message[i] == '}') {
        out.putIfAbsent(name, () => '');
        i++;
        continue;
      }
      expect(message[i], ',', reason: 'argument "$name" in "$message"');
      i++;
      skipSpace();
      final kind = ident();
      out[name] = kind;
      skipSpace();
      expect(message[i], ',', reason: '"$kind" of "$name" in "$message"');
      i++;
      // Branches: selector {message} ... }
      while (true) {
        skipSpace();
        if (message[i] == '}') {
          i++;
          break;
        }
        ident(); // =1, one, other, …
        skipSpace();
        expect(message[i], '{', reason: 'branch of "$name" in "$message"');
        i++;
        parseMessage(nested: true);
        expect(message[i], '}', reason: 'unclosed branch of "$name" in "$message"');
        i++;
      }
    }
  }

  parseMessage(nested: false);
  return out;
}

/// The `other` branch must exist in every plural and select.
bool hasOtherBranches(String message) {
  final args = icuArguments(message);
  if (!args.values.any((k) => k == 'plural' || k == 'select')) return true;
  return message.contains('other{') || message.contains('other {');
}

Map<String, Object?> _arb(String locale) =>
    jsonDecode(File('lib/ui/l10n/app_$locale.arb').readAsStringSync()) as Map<String, Object?>;

void main() {
  final en = _arb('en');
  final keys = en.keys.where((k) => !k.startsWith('@')).toList();
  final locales =
      Directory('lib/ui/l10n')
          .listSync()
          .map((f) => RegExp(r'app_(\w+)\.arb$').firstMatch(f.path)?.group(1))
          .whereType<String>()
          .where((l) => l != 'en')
          .toList()
        ..sort();

  test('every language Settings offers is translated, and the other way round', () {
    expect({...locales, 'en'}, appLanguages.keys.toSet());
  });

  test('English placeholders are declared', () {
    for (final k in keys) {
      final used = icuArguments(en[k]! as String).keys.toSet();
      final declared = ((en['@$k'] as Map?)?['placeholders'] as Map?)?.keys.toSet() ?? <Object?>{};
      expect(declared, containsAll(used), reason: k);
    }
  });

  for (final locale in locales) {
    group('app_$locale.arb', () {
      final arb = _arb(locale);

      test('declares its locale', () => expect(arb['@@locale'], locale));

      test('has every English key and no others', () {
        final own = arb.keys.where((k) => !k.startsWith('@')).toSet();
        expect(own.difference(keys.toSet()), isEmpty, reason: 'keys not in app_en.arb');
        expect(keys.toSet().difference(own), isEmpty, reason: 'untranslated keys');
      });

      test('placeholders, plurals and selects match English', () {
        for (final k in keys) {
          final message = arb[k];
          expect(message, isA<String>(), reason: k);
          expect((message! as String).trim(), isNotEmpty, reason: k);
          final enArgs = icuArguments(en[k]! as String);
          final args = icuArguments(message as String);
          final declared = ((en['@$k'] as Map?)?['placeholders'] as Map?)?.keys.toSet() ?? <Object?>{};
          expect(declared, containsAll(args.keys), reason: '$k uses a placeholder English does not declare');
          expect(
            args.keys.toSet(),
            containsAll(enArgs.keys.where((a) => !_optional.contains(a))),
            reason: '$k drops a placeholder',
          );
          // An English plural/select stays one (a translation may add a
          // plural where its grammar needs one, on an int placeholder).
          for (final e in enArgs.entries.where((e) => e.value.isNotEmpty)) {
            expect(args[e.key], e.value, reason: '$k: ${e.key} must stay a ${e.value}');
          }
          expect(hasOtherBranches(message), isTrue, reason: '$k: plural/select without "other"');
        }
      });
    });
  }

  test('the ICU reader handles nesting', () {
    expect(icuArguments('{count, plural, =1{1 dia} other{{count} dias}}'), {'count': 'plural'});
    expect(icuArguments('Hi {name}, {n, plural, one{x {name}} other{y}}'), {'name': '', 'n': 'plural'});
  });
}
