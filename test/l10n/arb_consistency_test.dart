import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _icuHeader = RegExp(r'\{(\w+)\s*,\s*(plural|select)\s*,');
final _simplePlaceholder = RegExp(r'\{(\w+)\}');

/// Parses the first ICU plural or select block in [message] into its top-level
/// branches and returns the end index right after the closing `}`.
/// Throws [FormatException] if braces are unbalanced or syntax is malformed.
({
  Map<String, String> branches,
  int start,
  int end,
  String selector,
  String kind,
})?
_parseIcuBlock(String message) {
  final match = _icuHeader.firstMatch(message);
  if (match == null) return null;

  final branches = <String, String>{};
  var i = match.end;
  final n = message.length;

  void skipWhitespace() {
    while (i < n &&
        (message[i] == ' ' ||
            message[i] == '\n' ||
            message[i] == '\r' ||
            message[i] == '\t')) {
      i++;
    }
  }

  while (i < n) {
    skipWhitespace();
    if (i < n && message[i] == '}') {
      return (
        branches: branches,
        start: match.start,
        end: i + 1,
        selector: match.group(1)!,
        kind: match.group(2)!,
      );
    }
    final keyStart = i;
    while (i < n &&
        message[i] != '{' &&
        message[i] != ' ' &&
        message[i] != '\n' &&
        message[i] != '\r' &&
        message[i] != '\t' &&
        message[i] != '}') {
      i++;
    }
    final branchKey = message.substring(keyStart, i);
    if (branchKey.isEmpty) {
      throw FormatException(
        'Expected ICU branch key at index $i in "$message"',
      );
    }
    skipWhitespace();
    if (i >= n || message[i] != '{') {
      throw FormatException(
        'Expected "{" after branch "$branchKey" in "$message"',
      );
    }
    i++; // consume '{'
    var depth = 1;
    final valueStart = i;
    while (i < n && depth > 0) {
      if (message[i] == '{') {
        depth++;
      } else if (message[i] == '}') {
        depth--;
      }
      if (depth > 0) i++;
    }
    if (depth != 0) {
      throw FormatException(
        'Unclosed "{" in branch "$branchKey" of "$message"',
      );
    }
    branches[branchKey] = message.substring(valueStart, i);
    i++; // consume closing '}'
  }
  throw FormatException('Unclosed ICU block in "$message"');
}

/// Extracts all placeholder names referenced anywhere in [message], both
/// inside ICU plural/select blocks and in surrounding prose.
Set<String> _extractPlaceholders(String message) {
  final names = <String>{};
  final block = _parseIcuBlock(message);
  if (block != null) {
    names.add(block.selector);
    for (final branchBody in block.branches.values) {
      for (final m in _simplePlaceholder.allMatches(branchBody)) {
        names.add(m.group(1)!);
      }
    }
    final outside =
        message.substring(0, block.start) + message.substring(block.end);
    for (final m in _simplePlaceholder.allMatches(outside)) {
      names.add(m.group(1)!);
    }
    return names;
  }
  for (final m in _simplePlaceholder.allMatches(message)) {
    names.add(m.group(1)!);
  }
  return names;
}

bool _hasBalancedBraces(String message) {
  var depth = 0;
  for (var i = 0; i < message.length; i++) {
    if (message[i] == '{') {
      depth++;
    } else if (message[i] == '}') {
      depth--;
      if (depth < 0) return false;
    }
  }
  return depth == 0;
}

Map<String, dynamic> _readArb(File file) =>
    jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;

Set<String> _messageKeys(Map<String, dynamic> arb) => {
  for (final key in arb.keys)
    if (!key.startsWith('@')) key,
};

void main() {
  final l10nDir = Directory('lib/l10n');
  final templateFile = File('lib/l10n/app_en.arb');
  final template = _readArb(templateFile);
  final templateKeys = _messageKeys(template);

  final arbFiles =
      l10nDir
          .listSync()
          .whereType<File>()
          .where(
            (f) => RegExp(r'^app_(.+)\.arb$').hasMatch(f.uri.pathSegments.last),
          )
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  // Regional/script override ARBs inherit their messages from their base
  // language ARB (`app_pt.arb`, `app_zh.arb`), which Flutter gen-l10n requires
  // as the fallback file.
  const overrideArbs = {'app_pt_BR.arb', 'app_zh_Hans.arb'};

  test('ships all ten languages (plus gen-l10n base fallbacks)', () {
    final names = arbFiles.map((f) => f.uri.pathSegments.last).toSet();
    expect(names, {
      'app_en.arb',
      'app_de.arb',
      'app_fr.arb',
      'app_es.arb',
      'app_it.arb',
      'app_nl.arb',
      'app_pl.arb',
      'app_pt.arb',
      'app_pt_BR.arb',
      'app_zh.arb',
      'app_zh_Hans.arb',
      'app_ja.arb',
    });
  });

  test('Chinese strings use the formal address', () {
    // docs/translations.md asks for 您, never the informal 你.
    for (final name in const ['app_zh.arb', 'app_zh_Hans.arb']) {
      final arb = _readArb(File('lib/l10n/$name'));
      final informal = _messageKeys(arb)
          .where((key) => (arb[key] as String).contains('你'))
          .toList();
      expect(informal, isEmpty, reason: 'Informal address (你) in $name');
    }
  });

  test('English strings capitalise glossary terms as documented', () {
    // The rule is in docs/translations.md. Calendar is left out: whether it
    // takes a capital depends on which calendar is meant.
    final ordinaryWord = RegExp(
      r'(?<!^|[.!?] |\{)\b(Documents?(?! Chat)|Librar(y|ies)|Accounts?|'
      r'Sources?|Reminders?|Share Links?|Saved Views?|Custom Fields?|'
      r'Processing Status|Recent Search(es)?|Proxy Headers?|'
      r'Client Certificates?|Correspondents?|Storage Paths?|Tags?|Trash)\b',
      multiLine: true,
    );
    final name = RegExp(
      r'\b(Instance|API Key|API Token|Archive Chat|Document Chat|'
      r'Built-in Archive|Companion Mode|Watched Folder)s?\b',
      caseSensitive: false,
    );
    const names = {
      'Instance',
      'API Key',
      'API Token',
      'Archive Chat',
      'Document Chat',
      'Built-in Archive',
      'Companion Mode',
      'Watched Folder',
    };
    final wrong = <String>[
      for (final key in templateKeys)
        // "Settings, API keys" quotes a label of the web interface.
        if ((template[key] as String).replaceAll('Settings, API keys', '')
            case final value
            when ordinaryWord.hasMatch(value) ||
                name
                    .allMatches(value)
                    .any((match) => !names.contains(match.group(1))))
          '$key: $value',
    ];
    expect(wrong, isEmpty);
  });

  test('every key is used in lib/', () {
    // A key counts as used when it is read as a member (`l10n.someKey`), so a
    // function or variable that shares its name does not keep it alive.
    final memberAccess = RegExp(r'\.\s*(\w+)');
    final used = <String>{
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart') &&
            !file.uri.path.contains('l10n/generated/'))
          for (final match in memberAccess.allMatches(file.readAsStringSync()))
            match.group(1)!,
    };
    final unused = templateKeys.difference(used);
    expect(
      unused,
      isEmpty,
      reason: 'Unused keys, remove them from all ARB files: $unused',
    );
  });

  for (final file in arbFiles) {
    final fileName = file.uri.pathSegments.last;
    final expectedLocale = RegExp(r'^app_(.+)\.arb$')
        .firstMatch(fileName)!
        .group(1)!;
    final isOverride = overrideArbs.contains(fileName);

    group(fileName, () {
      test('declares matching @@locale and expected keys of app_en.arb', () {
        final arb = _readArb(file);
        expect(arb['@@locale'], expectedLocale);

        final keys = _messageKeys(arb);
        final extra = keys.difference(templateKeys);
        expect(extra, isEmpty, reason: 'Extra keys in $fileName: $extra');
        if (!isOverride) {
          final missing = templateKeys.difference(keys);
          expect(
            missing,
            isEmpty,
            reason: 'Missing keys in $fileName: $missing',
          );
        }
      });

      test('matches placeholders and parses all plural/select messages', () {
        final arb = _readArb(file);
        final isPolish = expectedLocale == 'pl';
        final keysToCheck = isOverride ? _messageKeys(arb) : templateKeys;

        for (final key in keysToCheck) {
          final enValue = template[key] as String;
          final value = arb[key];
          expect(
            value,
            isA<String>(),
            reason: '$fileName:$key must be a string',
          );
          final str = value as String;
          expect(
            _hasBalancedBraces(str),
            isTrue,
            reason: '$fileName:$key has unbalanced braces: $str',
          );

          final expectedPlaceholders = _extractPlaceholders(enValue);
          final actualPlaceholders = _extractPlaceholders(str);
          expect(
            actualPlaceholders,
            expectedPlaceholders,
            reason: '$fileName:$key placeholder mismatch',
          );

          final enBlock = _parseIcuBlock(enValue);
          if (enBlock != null) {
            final block = _parseIcuBlock(str);
            expect(
              block,
              isNotNull,
              reason: '$fileName:$key must be an ICU ${enBlock.kind} message',
            );
            expect(
              block!.branches.containsKey('other'),
              isTrue,
              reason: '$fileName:$key must define an "other" branch',
            );
            if (isPolish && enBlock.kind == 'plural') {
              for (final required in const ['one', 'few', 'many', 'other']) {
                expect(
                  block.branches.containsKey(required),
                  isTrue,
                  reason:
                      '$fileName:$key Polish plural must define "$required" branch',
                );
              }
            }
          }
        }
      });
    });
  }
}
