import 'dart:io';
import 'package:stealth_enum_generator/src/cli/stealth_cli_engine.dart';

/// CLI: `dart run stealth_enum_generator:check [paths...] [options]`
///
/// Statically verifies native Dart `switch` exhaustiveness over `@StealthEnum`
/// types and audits for plain-text string leak configurations.
void main(List<String> args) {
  if (args.contains('--help') || args.contains('-h')) {
    stdout.writeln('''
Usage: dart run stealth_enum_generator:check [paths...] [options]

Options:
  --strict-strings          Fail if generateLabel: true, obfuscateNames: false,
                            or obfuscateStringFields: false is configured.
  --require-key             Warn if an enum lacks an enum-level secret key.
  --require-exhaustive-all  Require every switch over a StealthEnum (even
                            partial switches without StateError) to cover all variants.
  -h, --help                Show this help message.

Defaults to scanning ./lib when no paths are specified.
''');
    return;
  }

  final paths = <String>[];
  var strictStrings = false;
  var requireKey = false;
  var requireExhaustiveAll = false;

  for (final arg in args) {
    if (arg == '--strict-strings') {
      strictStrings = true;
    } else if (arg == '--require-key') {
      requireKey = true;
    } else if (arg == '--require-exhaustive-all') {
      requireExhaustiveAll = true;
    } else if (!arg.startsWith('-')) {
      paths.add(arg);
    }
  }

  final effectivePaths = paths.isEmpty ? ['lib'] : paths;
  final result = StealthCliEngine.check(
    paths: effectivePaths,
    strictStrings: strictStrings,
    requireKey: requireKey,
    requireExhaustiveAll: requireExhaustiveAll,
  );

  stdout.writeln(
      'Scanned ${result.enums.length} @StealthEnum declaration(s) across ${effectivePaths.join(', ')}.');

  for (final issue in result.issues) {
    if (issue.severity == 'error') {
      stderr.writeln(issue);
    } else {
      stdout.writeln(issue);
    }
  }

  if (result.hasErrors) {
    exitCode = 1;
  } else {
    stdout.writeln('All StealthEnum checks passed.');
  }
}
