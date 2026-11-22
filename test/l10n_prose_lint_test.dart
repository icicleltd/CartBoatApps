import 'dart:io';

import 'package:cartboat/core/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'l10n_allowlist.dart';

/// Catch-all guard for hard-coded English anywhere under lib/ (features, shared,
/// core, state, data): every string literal that reads like English prose must
///
///   * have a Bangla entry in the l10n tables (it is then translated at render time
///     with `context.trText(...)` / `Strings.active.text(...)`), or
///   * be listed in `kProseAllowlist` (fonts, brands, regexes, comparison constants).
///
/// It complements `l10n_lint_test.dart` (which bans literals in `Text(...)` and
/// `label:` style arguments) by also covering:
///   * ternaries and `??` fallbacks inside Text()/TextSpan(),
///   * validator `return '...'` strings, error messages and `ApiException('...')`,
///   * const lists / tuple tables that carry display names,
///   * everything outside lib/features (shared widgets, core, state, data, models).
///
/// Literals with `${...}` interpolation can never match a table entry, so they must
/// go through `context.tr(key, {args})` / `Strings.active.t(key, {args})`.
const _skipFiles = <String>{
  'lib/core/theme/phosphor_icons.g.dart', // generated glyph table
};
const _skipDirs = <String>['lib/core/l10n/'];

final _literal = RegExp(r'''(?<![A-Za-z0-9_])r?(['"])((?:\\.|\$\{[^}]*\}|(?!\1)[^\n\\])*)\1''');
final _translatedCall = RegExp(
  r'''(?:context\.(?:tr|trText|trValue|ago)|Strings\.active\.(?:t|text|value)|\.t)\([^()]*(?:\([^()]*\)[^()]*)*\)''',
);

String _norm(String raw) =>
    raw.replaceAll(r"\'", "'").replaceAll(r'\"', '"').replaceAll(r'\n', '\n').replaceAll(r'\$', r'$');

bool _isProse(String body) {
  final plain = body.replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), '');
  if (!RegExp(r'[A-Za-z]{2}').hasMatch(plain)) return false;
  if (RegExp(r'^(package:|dart:|assets/|https?://|/|\.|\d)').hasMatch(body)) return false;
  if (!body.contains(' ') && RegExp(r'^[a-z]').hasMatch(body)) return false; // identifiers, json keys, ids
  if (!body.contains(' ') && body.contains('_')) return false;
  if (RegExp(r'^(pb_|cb_|x-|X-|Bearer)').hasMatch(body)) return false;
  if (RegExp(r'^[a-z0-9_./:\-#@\[\]{}$?=&%+*,()<>|\\ ]*$').hasMatch(body) && !body.contains(' ')) return false;
  return true;
}

List<File> _libFiles() =>
    Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')).where((f) {
      final p = f.path.replaceAll('\\', '/');
      return !_skipFiles.contains(p) && !_skipDirs.any(p.startsWith);
    }).toList();

void main() {
  final english = <String>{for (final e in kAllStrings.values) e[0].toLowerCase()};

  test('every English prose literal in lib/ has a Bangla entry or is allowlisted', () {
    final offenders = <String>[];
    for (final f in _libFiles()) {
      final path = f.path.replaceAll('\\', '/');
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final raw = lines[i];
        final t = raw.trimLeft();
        if (t.startsWith('import ') || t.startsWith('export ') || t.startsWith('part ') || t.startsWith('//')) continue;
        var code = raw.replaceFirst(RegExp(r'\s//.*$'), '');
        code = code.replaceAll(_translatedCall, '');
        for (final m in _literal.allMatches(code)) {
          final body = m.group(2)!;
          if (!_isProse(body)) continue;
          if (kProseAllowlist.contains(body) || kUntranslatedAllowlist.contains(body)) continue;
          if (english.contains(_norm(body).toLowerCase())) continue;
          offenders.add("$path:${i + 1}  '$body'");
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'English text with no Bangla entry. Add a key to lib/core/l10n/strings_gaps.dart and use '
          'context.tr(...) / Strings.active.t(...), or allowlist it in test/l10n_allowlist.dart:\n'
          '${offenders.join('\n')}',
    );
  });

  // Text(...) / TextSpan(...) call arguments, with balanced parentheses, so ternaries and
  // `??` fallbacks are covered: `Text(done ? 'Done' : 'Pending')`.
  test('no English literal inside Text() / TextSpan() arguments (including ternaries)', () {
    final offenders = <String>[];
    final start = RegExp(r'\b(Text|TextSpan)\(');
    for (final f in _libFiles()) {
      final path = f.path.replaceAll('\\', '/');
      final src = f.readAsStringSync();
      for (final m in start.allMatches(src)) {
        // balanced-paren walk from just after "Text("
        var depth = 1;
        var i = m.end;
        final args = StringBuffer();
        while (i < src.length && depth > 0) {
          final c = src[i];
          if (c == '(') depth++;
          if (c == ')') depth--;
          if (c == "'" || c == '"') {
            // copy the literal whole (skips parens inside strings)
            final q = c;
            final from = i;
            i++;
            while (i < src.length && src[i] != q) {
              if (src[i] == r'\') i++;
              i++;
            }
            args.write(src.substring(from, (i + 1).clamp(0, src.length)));
            i++;
            continue;
          }
          if (depth > 0) args.write(c);
          i++;
        }
        var body = args.toString().replaceAll(_translatedCall, '');
        // only top-level arguments: drop nested calls like style: x.copyWith(color: 'x')
        String stripNested(String s) {
          final out = StringBuffer();
          var d = 0;
          for (var k = 0; k < s.length; k++) {
            final c = s[k];
            if (c == "'" || c == '"') {
              final q = c;
              final from = k;
              k++;
              while (k < s.length && s[k] != q) {
                if (s[k] == r'\') k++;
                k++;
              }
              if (d == 0) out.write(s.substring(from, (k + 1).clamp(0, s.length)));
              continue;
            }
            if (c == '(' || c == '[' || c == '{') d++;
            if (c == ')' || c == ']' || c == '}') d--;
            if (d == 0 && c != ')' && c != ']' && c != '}') out.write(c);
          }
          return out.toString();
        }

        body = stripNested(body);
        for (final lit in _literal.allMatches(body)) {
          final value = lit.group(2)!;
          if (!_isProse(value)) continue;
          if (kProseAllowlist.contains(value) || kUntranslatedAllowlist.contains(value)) continue;
          final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
          offenders.add("$path:$line  ${m.group(1)}(... '$value' ...)");
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'Translate these with context.tr(...) / context.trText(...):\n${offenders.join('\n')}',
    );
  });

  test('validators and error messages do not return untranslatable English', () {
    // `return 'Enter a valid email';` is only fine when the English text has a table entry
    // (the field translates it with trText); interpolated messages must use a key.
    final offenders = <String>[];
    final ret = RegExp(
      r'''\b(?:return|=>|throw\s+ApiException\()\s*\(?\s*(['"])((?:\\.|\$\{[^}]*\}|(?!\1)[^\n\\])*)\1''',
    );
    for (final f in _libFiles()) {
      final path = f.path.replaceAll('\\', '/');
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final code = lines[i].replaceAll(_translatedCall, '');
        for (final m in ret.allMatches(code)) {
          final body = m.group(2)!;
          if (!_isProse(body)) continue;
          if (kProseAllowlist.contains(body) || kUntranslatedAllowlist.contains(body)) continue;
          if (body.contains(r'$')) {
            offenders.add("$path:${i + 1}  interpolated '$body' (use a keyed string with {args})");
            continue;
          }
          if (!english.contains(_norm(body).toLowerCase())) offenders.add("$path:${i + 1}  '$body'");
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('the prose allowlist has no stale entries', () {
    final all = _libFiles().map((f) => f.readAsStringSync()).join('\n');
    for (final s in kProseAllowlist) {
      expect(
        all.contains("'$s'") || all.contains('"$s"') || all.contains(s),
        isTrue,
        reason: '"$s" is allowlisted but no longer in lib/',
      );
    }
  });
}
