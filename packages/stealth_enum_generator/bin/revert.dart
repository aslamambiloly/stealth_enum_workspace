import 'dart:io';
import 'package:stealth_enum_generator/src/cli/stealth_cli_engine.dart';

/// CLI: `dart run stealth_enum_generator:revert [paths...] [options]`
///
/// Reverts `@StealthEnum` annotated private enums cleanly back to standard
/// standalone Dart `enum` declarations with zero lock-in.
void main(List<String> args) {
  if (args.contains('--help') || args.contains('-h')) {
    stdout.writeln('''
Usage: dart run stealth_enum_generator:revert [paths...] [options]

Options:
  --enums=A,B     Only revert the comma-separated enum names.
  --plain         Emit plain enums (no rawValue/when/toJson helpers) and
                  rewrite simple .when() calls back to Dart switch expressions.
  --dry-run       Preview changes without modifying or deleting files.
  -h, --help      Show this help message.

By default, generates self-contained enhanced enums so existing .when(),
rawValue, toJson(), and fromJson() call sites continue compiling cleanly with
zero stealth_enum or build_runner dependency.
''');
    return;
  }

  final paths = <String>[];
  Set<String>? targetEnums;
  var plain = false;
  var dryRun = false;

  for (final arg in args) {
    if (arg.startsWith('--enums=')) {
      targetEnums = arg
          .substring('--enums='.length)
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toSet();
    } else if (arg == '--plain') {
      plain = true;
    } else if (arg == '--dry-run') {
      dryRun = true;
    } else if (!arg.startsWith('-')) {
      paths.add(arg);
    }
  }

  final effectivePaths = paths.isEmpty ? ['lib'] : paths;
  final result = StealthCliEngine.revert(
    paths: effectivePaths,
    targetEnums: targetEnums,
    plain: plain,
    dryRun: dryRun,
  );

  if (result.revertedEnums.isEmpty) {
    for (final n in result.notes) {
      stdout.writeln(n);
    }
    return;
  }

  final prefix = dryRun ? '[DRY RUN] Would revert' : 'Reverted';
  stdout.writeln(
      '$prefix ${result.revertedEnums.length} enum(s): ${result.revertedEnums.join(', ')}');
  for (final f in result.modifiedFiles) {
    stdout.writeln('  updated: $f');
  }
  for (final f in result.deletedFiles) {
    stdout.writeln('  deleted: $f');
  }
  for (final n in result.notes) {
    stdout.writeln('  note: $n');
  }
}
