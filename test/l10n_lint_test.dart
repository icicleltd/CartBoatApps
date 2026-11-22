import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'l10n_allowlist.dart';

/// Every user-visible `Text('...')` in lib/features must go through the l10n
/// layer (`context.tr(...)` / `context.trText(...)`). A literal English string
/// passed straight to Text() is a screen that stays English for Bangla users.
///
/// Proper nouns and other text that never changes language go in
/// `test/l10n_allowlist.dart`.
void main() {
  // Text( 'literal' / Text(const 'literal' ... also across line breaks.
  // The literal body may contain `${...}` interpolations with nested quotes, so strip those first.
  final literal = RegExp(r'''\bText\(\s*(['"])((?:\\.|\$\{[^}]*\}|(?!\1).)*)\1''', dotAll: true);

  Iterable<File> dartFiles() =>
      Directory('lib/features').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));

  test('no hard-coded English Text() literals in lib/features', () {
    final offenders = <String>[];
    for (final f in dartFiles()) {
      final src = f.readAsStringSync();
      for (final m in literal.allMatches(src)) {
        final value = m.group(2)!;
        // the text outside ${...} / $name interpolations
        final plain = value.replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), '');
        if (!RegExp(r'[A-Za-z]{2}').hasMatch(plain)) continue;
        if (kUntranslatedAllowlist.contains(value)) continue;
        final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
        offenders.add("${f.path.replaceAll('\\', '/')}:$line  Text('$value')");
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'Translate these with context.tr(...), or allowlist proper nouns:\n${offenders.join('\n')}',
    );
  });

  // Named arguments that end up on screen or in a screen reader: label: 'Foo', hint: 'Foo', tooltip: 'Foo' ...
  final namedArg = RegExp(
    r'''\b(?:label|labelText|hintText|hint|tooltip|semanticLabel|title|subtitle|message|helperText|errorText)\s*:\s*(?:const\s+)?(['"])((?:\\.|\$\{[^}]*\}|(?!\1).)*)\1''',
    dotAll: true,
  );

  test('no hard-coded English label/hint/tooltip/title literals in lib/features', () {
    final offenders = <String>[];
    for (final f in dartFiles()) {
      if (kTranslatedAtRenderFiles.contains(f.path.replaceAll('\\', '/'))) continue;
      final src = f.readAsStringSync();
      for (final m in namedArg.allMatches(src)) {
        final value = m.group(2)!;
        final plain = value.replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), '');
        if (!RegExp(r'[A-Za-z]{2}').hasMatch(plain)) continue;
        if (kUntranslatedAllowlist.contains(value)) continue;
        final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
        offenders.add("${f.path.replaceAll('\\', '/')}:$line  ${m.group(0)!.split('\n').first}");
      }
    }
    expect(offenders, isEmpty, reason: 'Translate these with context.tr(...):\n${offenders.join('\n')}');
  });

  test('the allowlist has no stale entries', () {
    final all = dartFiles().map((f) => f.readAsStringSync()).join('\n');
    for (final s in kUntranslatedAllowlist) {
      expect(all.contains("'$s'"), isTrue, reason: '"$s" is allowlisted but no longer in the code');
    }
  });
}
