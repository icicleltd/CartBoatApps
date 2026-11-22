// Verifies the release-signing guard is still in place. Run before tagging a release:
//
//   dart run tool/check_release.dart
//
// It does not build anything. It reads android/app/build.gradle.kts and .gitignore and fails (exit 1)
// if the guard that stops a debug-signed release was removed or weakened.
import 'dart:io';

/// Returns a list of problems; empty means the guard is intact.
List<String> checkRelease([String root = '.']) {
  final problems = <String>[];
  final gradle = File('$root/android/app/build.gradle.kts');
  if (!gradle.existsSync()) return ['android/app/build.gradle.kts not found'];
  final src = gradle.readAsStringSync();

  void need(String needle, String why) {
    if (!src.contains(needle)) problems.add('build.gradle.kts: missing `$needle` ($why)');
  }

  need('gradle.taskGraph.whenReady', 'the guard must run for every release task graph');
  need('GradleException', 'a release without key.properties must FAIL, not warn');
  need('ALLOW_DEBUG_SIGNED_RELEASE', 'the only documented escape hatch');
  need('CARTBOAT_KEY_PROPERTIES', 'CI secret-file override');
  need('containsKey("storeFile")', 'the release signing config is only used when a keystore is configured');
  for (final task in ['assemble', 'bundle', 'package']) {
    need('startsWith("$task")', 'release $task tasks must be guarded');
  }
  if (RegExp(r'ALLOW_DEBUG_SIGNED_RELEASE"\)\s*[!=]=\s*"(?!true")').hasMatch(src)) {
    problems.add('build.gradle.kts: the escape hatch must require exactly "true"');
  }

  final ignore = File('$root/.gitignore');
  final androidIgnore = File('$root/android/.gitignore');
  final ignored = [ignore, androidIgnore].where((f) => f.existsSync()).map((f) => f.readAsStringSync()).join('\n');
  if (!ignored.contains('key.properties')) problems.add('key.properties is not git-ignored');
  if (!RegExp(r'\*\.(jks|keystore)').hasMatch(ignored)) {
    problems.add('keystore files (*.jks / *.keystore) are not git-ignored');
  }
  return problems;
}

void main(List<String> args) {
  final problems = checkRelease(args.isEmpty ? '.' : args.first);
  if (problems.isEmpty) {
    stdout.writeln('Release signing guard: OK');
    return;
  }
  stderr.writeln('Release signing guard: FAILED');
  for (final p in problems) {
    stderr.writeln('  - $p');
  }
  exit(1);
}
