import 'dart:io';
import 'package:stealth_enum_generator/src/cli/stealth_cli_engine.dart';

/// CLI: `dart run stealth_enum_generator:migrate [paths...] [options]`
///
/// Converts standard public Dart `enum` declarations to `@StealthEnum()`
/// private enums, updates switches with fail-closed branches (or `.when()`),
/// and auto-enables `generateName: true` if `.name` / `byName()` is detected.
void main(List<String> args) {
  if (args.contains('--help') || args.contains('-h')) {
    stdout.writeln('''
Usage: dart run stealth_enum_generator:migrate [paths...] [options]

Options:
  --enums=A,B     Only migrate the comma-separated enum names (Selective Stealth).
  --key=<secret>  Embed key in @StealthEnum(key: ...) (or prefer build.yaml / env).
  --use-when      Rewrite simple exhaustive switches to .when() calls.
  --dry-run       Preview changes without writing to disk.
  -h, --help      Show this help message.

Defaults to scanning ./lib when no paths are specified.
''');
    return;
  }

  final paths = <String>[];
  Set<String>? targetEnums;
  String? secretKey;
  var useWhen = false;
  var dryRun = false;

  for (final arg in args) {
    if (arg.startsWith('--enums=')) {
      targetEnums = arg
          .substring('--enums='.length)
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toSet();
    } else if (arg.startsWith('--key=')) {
      secretKey = arg.substring('--key='.length);
    } else if (arg == '--use-when') {
      useWhen = true;
    } else if (arg == '--dry-run') {
      dryRun = true;
    } else if (!arg.startsWith('-')) {
      paths.add(arg);
    }
  }

  final effectivePaths = paths.isEmpty ? ['lib'] : paths;
  final result = StealthCliEngine.migrate(
    paths: effectivePaths,
    targetEnums: targetEnums,
    secretKey: secretKey,
    useWhen: useWhen,
    dryRun: dryRun,
  );

  for (final w in result.warnings) {
    stderr.writeln(w);
  }

  if (result.migratedEnums.isEmpty) {
    stdout.writeln('No public enums migrated.');
    return;
  }

  final prefix = dryRun ? '[DRY RUN] Would migrate' : 'Migrated';
  stdout.writeln(
      '$prefix ${result.migratedEnums.length} enum(s): ${result.migratedEnums.join(', ')}');
  for (final f in result.modifiedFiles) {
    stdout.writeln('  updated: $f');
  }
  if (!dryRun) {
    stdout.writeln(
        '\nNext step: run `dart run build_runner build --delete-conflicting-outputs`');
  }
}
