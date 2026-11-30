import 'dart:io';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:stealth_enum_generator/src/ast_compat.dart';
import 'package:stealth_enum_generator/src/xor_obfuscator.dart';

/// Metadata about a discovered `@StealthEnum` declaration in source code.
class DiscoveredStealthEnum {
  final String filePath;
  final String sourceName;
  final String publicName;
  final List<String> constants;
  final Map<String, int> explicitValues;
  final bool hasKey;
  final bool generateLabel;
  final bool generateName;
  final bool obfuscateNames;
  final bool obfuscateStringFields;
  final int line;

  const DiscoveredStealthEnum({
    required this.filePath,
    required this.sourceName,
    required this.publicName,
    required this.constants,
    required this.explicitValues,
    required this.hasKey,
    required this.generateLabel,
    required this.generateName,
    required this.obfuscateNames,
    required this.obfuscateStringFields,
    required this.line,
  });
}

/// Diagnostic issue reported by `stealth_enum_generator:check`.
class StealthCheckIssue {
  final String severity; // 'error' | 'warning'
  final String filePath;
  final int line;
  final String message;

  const StealthCheckIssue({
    required this.severity,
    required this.filePath,
    required this.line,
    required this.message,
  });

  @override
  String toString() => '[$severity] $filePath:$line: $message';
}

/// Result summary for `check`.
class CheckResult {
  final List<DiscoveredStealthEnum> enums;
  final List<StealthCheckIssue> issues;

  const CheckResult({required this.enums, required this.issues});

  bool get hasErrors => issues.any((i) => i.severity == 'error');
}

/// Result summary for `migrate`.
class MigrateResult {
  final List<String> migratedEnums;
  final List<String> modifiedFiles;
  final List<String> warnings;

  const MigrateResult({
    required this.migratedEnums,
    required this.modifiedFiles,
    required this.warnings,
  });
}

/// Result summary for `revert`.
class RevertResult {
  final List<String> revertedEnums;
  final List<String> modifiedFiles;
  final List<String> deletedFiles;
  final List<String> notes;

  const RevertResult({
    required this.revertedEnums,
    required this.modifiedFiles,
    required this.deletedFiles,
    required this.notes,
  });
}

/// Core AST-powered migration, revert, and static-verification engine.
class StealthCliEngine {
  StealthCliEngine._();

  /// Collects all user `.dart` files under [paths], excluding generated files
  /// and `.dart_tool/` / `build/`.
  static List<File> collectDartFiles(List<String> paths) {
    final result = <File>[];
    final seen = <String>{};

    void addIfValid(File f) {
      final norm = p.normalize(f.absolute.path);
      if (seen.contains(norm)) return;
      if (!norm.endsWith('.dart')) return;
      if (norm.endsWith('.g.dart') ||
          norm.endsWith('.freezed.dart') ||
          norm.endsWith('.stealth_enum.g.part')) {
        return;
      }
      final parts = p.split(norm);
      if (parts.contains('.dart_tool') || parts.contains('build')) return;
      seen.add(norm);
      result.add(File(norm));
    }

    for (final rawPath in paths) {
      final entityType = FileSystemEntity.typeSync(rawPath);
      if (entityType == FileSystemEntityType.file) {
        addIfValid(File(rawPath));
      } else if (entityType == FileSystemEntityType.directory) {
        for (final entry in Directory(rawPath)
            .listSync(recursive: true, followLinks: false)) {
          if (entry is File) {
            addIfValid(entry);
          }
        }
      }
    }

    result.sort((a, b) => a.path.compareTo(b.path));
    return result;
  }

  /// Migrates standard public `enum Foo` declarations under [paths] to
  /// `@StealthEnum() enum _Foo` with zero call-site breakage.
  static MigrateResult migrate({
    required List<String> paths,
    Set<String>? targetEnums,
    String? secretKey,
    bool useWhen = false,
    bool dryRun = false,
  }) {
    final files = collectDartFiles(paths);
    final parsedUnits = <String, _ParsedFile>{};
    for (final f in files) {
      final content = f.readAsStringSync();
      final parsed = parseString(content: content, throwIfDiagnostics: false);
      parsedUnits[f.path] = _ParsedFile(f, content, parsed.unit);
    }

    // 1. Discover public non-@StealthEnum enums eligible for migration.
    final enumsToMigrate = <String, _EnumMigrationTarget>{};
    for (final pf in parsedUnits.values) {
      for (final decl in pf.unit.declarations) {
        if (decl is! EnumDeclaration) continue;
        final name = enumDeclarationName(decl);
        if (name.startsWith('_')) continue;
        if (_hasAnnotation(decl.metadata, 'StealthEnum')) continue;
        if (targetEnums != null &&
            targetEnums.isNotEmpty &&
            !targetEnums.contains(name)) {
          continue;
        }
        final constants =
            enumDeclarationConstants(decl).map((c) => c.name.lexeme).toList();
        enumsToMigrate[name] = _EnumMigrationTarget(
          filePath: pf.file.path,
          declaration: decl,
          publicName: name,
          privateName: '_$name',
          constants: constants,
          needsGenerateName: false,
        );
      }
    }

    if (enumsToMigrate.isEmpty) {
      return const MigrateResult(
        migratedEnums: [],
        modifiedFiles: [],
        warnings: ['No eligible public enums found to migrate.'],
      );
    }

    // 2. Scan all files for `.name` / `.byName(` / `.asNameMap(` usage per enum.
    for (final pf in parsedUnits.values) {
      final detector = _NameUsageVisitor(enumsToMigrate.keys.toSet());
      pf.unit.accept(detector);
      for (final enumName in detector.enumsUsingName) {
        final target = enumsToMigrate[enumName];
        if (target != null) {
          target.needsGenerateName = true;
        }
      }
    }

    final modifiedFiles = <String>[];
    final warnings = <String>[];
    final migratedNames = enumsToMigrate.keys.toList();

    // 3. Apply edits file-by-file.
    for (final pf in parsedUnits.values) {
      final edits = <TextEdit>[];
      final localTargets = enumsToMigrate.values
          .where((e) => e.filePath == pf.file.path)
          .toList();

      if (localTargets.isNotEmpty) {
        _addMigrationHeaderEdits(pf, localTargets, edits);
        for (final t in localTargets) {
          _addEnumDeclarationMigrationEdits(
            pf,
            t,
            secretKey: secretKey,
            edits: edits,
          );
        }
      }

      // Update switch expressions/statements referencing migrated enums.
      final switchVisitor = _SwitchMigrationVisitor(
        enumsByName: enumsToMigrate,
        useWhen: useWhen,
        warnings: warnings,
        filePath: pf.file.path,
      );
      pf.unit.accept(switchVisitor);
      edits.addAll(switchVisitor.edits);

      if (edits.isNotEmpty) {
        final updated = applyTextEdits(pf.content, edits);
        if (updated != pf.content) {
          modifiedFiles.add(pf.file.path);
          if (!dryRun) {
            pf.file.writeAsStringSync(updated);
          }
        }
      }
    }

    return MigrateResult(
      migratedEnums: migratedNames,
      modifiedFiles: modifiedFiles,
      warnings: warnings,
    );
  }

  /// Reverts `@StealthEnum` annotated private enums back into standard Dart enums.
  ///
  /// When [plain] is `false` (default), generates a self-contained enhanced
  /// `enum` preserving `rawValue`, `when()`, `maybeWhen()`, `toJson()`,
  /// `fromJson()`, and `tryFromRawValue()` with zero dependencies.
  ///
  /// When [plain] is `true`, emits a minimal standard `enum` and rewrites
  /// `x.when(...)` call sites back into native Dart 3 `switch` expressions.
  static RevertResult revert({
    required List<String> paths,
    Set<String>? targetEnums,
    bool plain = false,
    bool dryRun = false,
  }) {
    final files = collectDartFiles(paths);
    final parsedUnits = <String, _ParsedFile>{};
    for (final f in files) {
      final content = f.readAsStringSync();
      final parsed = parseString(content: content, throwIfDiagnostics: false);
      parsedUnits[f.path] = _ParsedFile(f, content, parsed.unit);
    }

    final targetsByPublicName = <String, _EnumRevertTarget>{};
    final allStealthByFile = <String, int>{};

    for (final pf in parsedUnits.values) {
      var stealthCountInFile = 0;
      for (final decl in pf.unit.declarations) {
        if (decl is! EnumDeclaration) continue;
        final stealthAnn = _findAnnotation(decl.metadata, 'StealthEnum');
        if (stealthAnn == null) continue;
        stealthCountInFile++;

        final sourceName = enumDeclarationName(decl);
        final publicName = _readNamedStringArg(stealthAnn, 'name') ??
            (sourceName.startsWith('_') ? sourceName.substring(1) : sourceName);

        if (targetEnums != null &&
            targetEnums.isNotEmpty &&
            !targetEnums.contains(publicName) &&
            !targetEnums.contains(sourceName)) {
          continue;
        }

        final constants = enumDeclarationConstants(decl);
        final constNames = constants.map((c) => c.name.lexeme).toList();
        final rawValues = _resolveCurrentRawValues(
          sourceFilePath: pf.file.path,
          publicName: publicName,
          constants: constants,
          stealthAnn: stealthAnn,
        );

        targetsByPublicName[publicName] = _EnumRevertTarget(
          filePath: pf.file.path,
          declaration: decl,
          stealthAnnotation: stealthAnn,
          sourceName: sourceName,
          publicName: publicName,
          constants: constants,
          constNames: constNames,
          rawValues: rawValues,
        );
      }
      allStealthByFile[pf.file.path] = stealthCountInFile;
    }

    if (targetsByPublicName.isEmpty) {
      return const RevertResult(
        revertedEnums: [],
        modifiedFiles: [],
        deletedFiles: [],
        notes: ['No @StealthEnum declarations found to revert.'],
      );
    }

    final modifiedFiles = <String>[];
    final deletedFiles = <String>[];
    final notes = <String>[];
    final revertedNames =
        targetsByPublicName.values.map((e) => e.publicName).toList();

    for (final pf in parsedUnits.values) {
      final edits = <TextEdit>[];
      final localTargets = targetsByPublicName.values
          .where((e) => e.filePath == pf.file.path)
          .toList();

      if (localTargets.isNotEmpty) {
        final revertingAllInFile =
            localTargets.length == (allStealthByFile[pf.file.path] ?? 0);

        for (final t in localTargets) {
          _addRevertEnumEdits(
            pf,
            t,
            plain: plain,
            edits: edits,
          );
        }

        if (revertingAllInFile) {
          _addRevertHeaderCleanupEdits(
            pf,
            dryRun: dryRun,
            edits: edits,
            deletedFiles: deletedFiles,
            notes: notes,
          );
        }
      }

      if (plain) {
        final whenVisitor = _WhenToSwitchVisitor(
          targetsByPublicName: targetsByPublicName,
          sourceCode: pf.content,
        );
        pf.unit.accept(whenVisitor);
        edits.addAll(whenVisitor.edits);
      }

      if (edits.isNotEmpty) {
        final updated = applyTextEdits(pf.content, edits);
        if (updated != pf.content) {
          modifiedFiles.add(pf.file.path);
          if (!dryRun) {
            pf.file.writeAsStringSync(updated);
          }
        }
      }
    }

    return RevertResult(
      revertedEnums: revertedNames,
      modifiedFiles: modifiedFiles,
      deletedFiles: deletedFiles,
      notes: notes,
    );
  }

  /// Statically verifies switch exhaustiveness and string-leak hygiene across
  /// `@StealthEnum` types under [paths].
  static CheckResult check({
    required List<String> paths,
    bool strictStrings = false,
    bool requireKey = false,
    bool requireExhaustiveAll = false,
  }) {
    final files = collectDartFiles(paths);
    final parsedUnits = <String, _ParsedFile>{};
    for (final f in files) {
      final content = f.readAsStringSync();
      final parsed = parseString(content: content, throwIfDiagnostics: false);
      parsedUnits[f.path] = _ParsedFile(f, content, parsed.unit);
    }

    final discovered = <DiscoveredStealthEnum>[];
    final byPublicName = <String, DiscoveredStealthEnum>{};
    final issues = <StealthCheckIssue>[];

    for (final pf in parsedUnits.values) {
      for (final decl in pf.unit.declarations) {
        if (decl is! EnumDeclaration) continue;
        final stealthAnn = _findAnnotation(decl.metadata, 'StealthEnum');
        if (stealthAnn == null) continue;

        final sourceName = enumDeclarationName(decl);
        final publicName = _readNamedStringArg(stealthAnn, 'name') ??
            (sourceName.startsWith('_') ? sourceName.substring(1) : sourceName);
        final constants = enumDeclarationConstants(decl);
        final constNames = constants.map((c) => c.name.lexeme).toList();
        final explicitMap = <String, int>{};
        for (final c in constants) {
          final valAnn = _findAnnotation(c.metadata, 'StealthValue');
          if (valAnn != null) {
            final v = _readFirstIntArg(valAnn);
            if (v != null) explicitMap[c.name.lexeme] = v;
          }
        }

        final hasKey = _readNamedStringArg(stealthAnn, 'key') != null;
        final generateLabel =
            _readNamedBoolArg(stealthAnn, 'generateLabel') ?? false;
        final generateName =
            _readNamedBoolArg(stealthAnn, 'generateName') ?? false;
        final obfuscateNames =
            _readNamedBoolArg(stealthAnn, 'obfuscateNames') ?? true;
        final obfuscateStringFields =
            _readNamedBoolArg(stealthAnn, 'obfuscateStringFields') ?? true;
        final line = parsedLineOf(pf.content, decl.offset);

        final info = DiscoveredStealthEnum(
          filePath: pf.file.path,
          sourceName: sourceName,
          publicName: publicName,
          constants: constNames,
          explicitValues: explicitMap,
          hasKey: hasKey,
          generateLabel: generateLabel,
          generateName: generateName,
          obfuscateNames: obfuscateNames,
          obfuscateStringFields: obfuscateStringFields,
          line: line,
        );
        discovered.add(info);
        byPublicName[publicName] = info;

        if (!sourceName.startsWith('_')) {
          issues.add(
            StealthCheckIssue(
              severity: 'error',
              filePath: pf.file.path,
              line: line,
              message:
                  '@StealthEnum on "$sourceName" must be private (leading underscore "_$sourceName").',
            ),
          );
        }

        if (strictStrings) {
          if (generateLabel) {
            issues.add(
              StealthCheckIssue(
                severity: 'error',
                filePath: pf.file.path,
                line: line,
                message:
                    'Enum "$publicName" enables generateLabel: true, leaking plain-text labels into AOT binaries.',
              ),
            );
          }
          if (generateName && !obfuscateNames) {
            issues.add(
              StealthCheckIssue(
                severity: 'error',
                filePath: pf.file.path,
                line: line,
                message:
                    'Enum "$publicName" enables generateName: true with obfuscateNames: false.',
              ),
            );
          }
          if (!obfuscateStringFields) {
            issues.add(
              StealthCheckIssue(
                severity: 'error',
                filePath: pf.file.path,
                line: line,
                message: 'Enum "$publicName" disables obfuscateStringFields.',
              ),
            );
          }
        }

        if (requireKey && !hasKey && explicitMap.length < constNames.length) {
          issues.add(
            StealthCheckIssue(
              severity: 'warning',
              filePath: pf.file.path,
              line: line,
              message:
                  'Enum "$publicName" has no enum-level key (ensure build.yaml or STEALTH_ENUM_KEY supplies a key).',
            ),
          );
        }
      }
    }

    // Check switch exhaustiveness across all files.
    for (final pf in parsedUnits.values) {
      final checker = _SwitchCheckVisitor(
        enumsByPublicName: byPublicName,
        content: pf.content,
        filePath: pf.file.path,
        requireExhaustiveAll: requireExhaustiveAll,
        issues: issues,
      );
      pf.unit.accept(checker);
    }

    return CheckResult(enums: discovered, issues: issues);
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  static int parsedLineOf(String content, int offset) {
    var line = 1;
    final limit = offset.clamp(0, content.length);
    for (var i = 0; i < limit; i++) {
      if (content.codeUnitAt(i) == 0x0A) line++;
    }
    return line;
  }

  static Annotation? _findAnnotation(
    NodeList<Annotation> metadata,
    String name,
  ) {
    for (final ann in metadata) {
      if (ann.name.name == name) return ann;
    }
    return null;
  }

  static bool _hasAnnotation(NodeList<Annotation> metadata, String name) =>
      _findAnnotation(metadata, name) != null;

  static String? _readNamedStringArg(Annotation ann, String argName) {
    final args = ann.arguments?.arguments;
    if (args == null) return null;
    for (final arg in args) {
      final named = namedArgumentParts(arg);
      if (named != null && named.name == argName) {
        final expr = named.expression;
        if (expr is SimpleStringLiteral) return expr.value;
      }
    }
    return null;
  }

  static bool? _readNamedBoolArg(Annotation ann, String argName) {
    final args = ann.arguments?.arguments;
    if (args == null) return null;
    for (final arg in args) {
      final named = namedArgumentParts(arg);
      if (named != null && named.name == argName) {
        final expr = named.expression;
        if (expr is BooleanLiteral) return expr.value;
      }
    }
    return null;
  }

  static int? _readNamedIntArg(Annotation ann, String argName) {
    final args = ann.arguments?.arguments;
    if (args == null) return null;
    for (final arg in args) {
      final named = namedArgumentParts(arg);
      if (named != null && named.name == argName) {
        final expr = named.expression;
        if (expr is IntegerLiteral) return expr.value;
      }
    }
    return null;
  }

  static int? _readFirstIntArg(Annotation ann) {
    final args = ann.arguments?.arguments;
    if (args == null || args.isEmpty) return null;
    final first = args.first;
    if (first is IntegerLiteral) return first.value;
    return null;
  }

  static void _addMigrationHeaderEdits(
    _ParsedFile pf,
    List<_EnumMigrationTarget> targets,
    List<TextEdit> edits,
  ) {
    final content = pf.content;
    final fileName = p.basenameWithoutExtension(pf.file.path);
    final partDirective = "part '$fileName.g.dart';";
    const importDirective = "import 'package:stealth_enum/stealth_enum.dart';";
    const ignoreComment = '// ignore_for_file: unused_element, unused_field';

    final hasIgnore =
        content.contains('unused_element') && content.contains('unused_field');
    final hasImport = pf.unit.directives.any(
      (d) =>
          d is ImportDirective &&
          d.uri.stringValue == 'package:stealth_enum/stealth_enum.dart',
    );
    final hasPart = pf.unit.directives.any(
      (d) => d is PartDirective && d.uri.stringValue == '$fileName.g.dart',
    );

    if (!hasIgnore) {
      edits.add(const TextEdit(0, 0, '$ignoreComment\n\n'));
    }

    if (!hasImport) {
      final imports = pf.unit.directives.whereType<ImportDirective>().toList();
      if (imports.isNotEmpty) {
        final lastImport = imports.last;
        edits.add(TextEdit(lastImport.end, 0, '\n$importDirective'));
      } else {
        final libDirs =
            pf.unit.directives.whereType<LibraryDirective>().toList();
        final libDir = libDirs.isEmpty ? null : libDirs.first;
        if (libDir != null) {
          edits.add(TextEdit(libDir.end, 0, '\n\n$importDirective'));
        } else {
          edits.add(const TextEdit(0, 0, '$importDirective\n\n'));
        }
      }
    }

    if (!hasPart) {
      final parts = pf.unit.directives.whereType<PartDirective>().toList();
      final imports = pf.unit.directives.whereType<ImportDirective>().toList();
      if (parts.isNotEmpty) {
        edits.add(TextEdit(parts.last.end, 0, '\n$partDirective'));
      } else if (imports.isNotEmpty) {
        edits.add(TextEdit(imports.last.end, 0, '\n\n$partDirective'));
      } else {
        final decls = pf.unit.declarations;
        final pos = decls.isEmpty ? 0 : decls.first.offset;
        edits.add(TextEdit(pos, 0, '$partDirective\n\n'));
      }
    }
  }

  static void _addEnumDeclarationMigrationEdits(
    _ParsedFile pf,
    _EnumMigrationTarget target, {
    required String? secretKey,
    required List<TextEdit> edits,
  }) {
    final decl = target.declaration;
    final params = <String>[];
    if (secretKey != null && secretKey.isNotEmpty) {
      params.add("key: '$secretKey'");
    }
    if (target.needsGenerateName) {
      params.add('generateName: true');
    }
    final annText = params.isEmpty
        ? '@StealthEnum()'
        : '@StealthEnum(${params.join(', ')})';

    final insertOffset = decl.documentationComment != null
        ? decl.documentationComment!.end
        : decl.offset;
    final prefix = decl.documentationComment != null ? '\n' : '';
    final suffix = decl.documentationComment != null ? '' : '\n';
    edits.add(TextEdit(insertOffset, 0, '$prefix$annText$suffix'));

    // Rename enum name token and internal references inside the enum body.
    final renamer = _EnumSelfRenameVisitor(
      sourceName: target.publicName,
      targetName: target.privateName,
      declOffset: decl.offset,
      declEnd: decl.end,
    );
    decl.accept(renamer);
    edits.addAll(renamer.edits);
  }

  static Map<String, int> _resolveCurrentRawValues({
    required String sourceFilePath,
    required String publicName,
    required List<EnumConstantDeclaration> constants,
    required Annotation stealthAnn,
  }) {
    final result = <String, int>{};
    // 1. Try reading exact generated hex constants from companion .g.dart if present.
    final dir = p.dirname(sourceFilePath);
    final base = p.basenameWithoutExtension(sourceFilePath);
    final gFile = File(p.join(dir, '$base.g.dart'));
    if (gFile.existsSync()) {
      final gContent = gFile.readAsStringSync();
      final extPattern = RegExp(
        'static const ${RegExp.escape(publicName)} (\\w+) = ${RegExp.escape(publicName)}\\._\\((0x[0-9A-Fa-f]+)\\);',
      );
      for (final match in extPattern.allMatches(gContent)) {
        final name = match.group(1)!;
        final hexVal = int.parse(match.group(2)!.substring(2), radix: 16);
        result[name] = hexVal;
      }
    }

    // 2. Fallback to @StealthValue or HMAC-SHA256 derivation for any missing constant.
    final keyArg = _readNamedStringArg(stealthAnn, 'key');
    final seedArg = _readNamedIntArg(stealthAnn, 'seed');
    final keyBytes = StealthXorObfuscator.resolveKeyBytes(
      keyOverride: keyArg,
      seedOverride: seedArg,
    );
    final used = result.values.toSet();

    for (final c in constants) {
      final name = c.name.lexeme;
      if (result.containsKey(name)) continue;

      final valAnn = _findAnnotation(c.metadata, 'StealthValue');
      if (valAnn != null) {
        final explicit = _readFirstIntArg(valAnn);
        if (explicit != null) {
          result[name] = explicit;
          used.add(explicit);
          continue;
        }
      }

      final digest = Hmac(sha256, keyBytes)
          .convert(utf8.encode('$publicName::$name'))
          .bytes;
      final raw = ((digest[0] & 0xFF) << 24) |
          ((digest[1] & 0xFF) << 16) |
          ((digest[2] & 0xFF) << 8) |
          (digest[3] & 0xFF);
      final pos = raw & 0x7FFFFFFF;
      var val = pos < 0x10000000 ? pos + 0x10000000 : pos;
      var probe = 0;
      while (used.contains(val)) {
        probe++;
        final d2 = Hmac(sha256, utf8.encode('stealth_probe:$probe'))
            .convert(utf8.encode('$publicName::$name::$val'))
            .bytes;
        final r2 = ((d2[0] & 0xFF) << 24) |
            ((d2[1] & 0xFF) << 16) |
            ((d2[2] & 0xFF) << 8) |
            (d2[3] & 0xFF);
        final p2 = r2 & 0x7FFFFFFF;
        val = p2 < 0x10000000 ? p2 + 0x10000000 : p2;
      }
      used.add(val);
      result[name] = val;
    }

    return result;
  }

  static void _addRevertEnumEdits(
    _ParsedFile pf,
    _EnumRevertTarget target, {
    required bool plain,
    required List<TextEdit> edits,
  }) {
    final decl = target.declaration;

    // 1. Remove @StealthEnum(...) annotation (and trailing newline/whitespace).
    final ann = target.stealthAnnotation;
    var removeEnd = ann.end;
    while (removeEnd < pf.content.length &&
        (pf.content[removeEnd] == ' ' || pf.content[removeEnd] == '\t')) {
      removeEnd++;
    }
    if (removeEnd < pf.content.length && pf.content[removeEnd] == '\n') {
      removeEnd++;
    }
    edits.add(TextEdit(ann.offset, removeEnd - ann.offset, ''));

    // 2. Remove @StealthValue(...) annotations on constants.
    for (final c in target.constants) {
      final valAnn = _findAnnotation(c.metadata, 'StealthValue');
      if (valAnn != null) {
        var end = valAnn.end;
        while (end < pf.content.length &&
            (pf.content[end] == ' ' ||
                pf.content[end] == '\t' ||
                pf.content[end] == '\n')) {
          end++;
        }
        edits.add(TextEdit(valAnn.offset, end - valAnn.offset, ''));
      }
    }

    // 3. Rename _SourceName -> PublicName across the enum declaration.
    final renamer = _EnumSelfRenameVisitor(
      sourceName: target.sourceName,
      targetName: target.publicName,
      declOffset: decl.offset,
      declEnd: decl.end,
    );
    decl.accept(renamer);
    edits.addAll(renamer.edits);

    // 4. If not --plain, inline self-contained enhanced enum helpers before `}`.
    if (!plain) {
      final semicolon = enumDeclarationSemicolon(decl);
      final rightBracket = enumDeclarationRightBracket(decl);
      final hasMembers = enumDeclarationMembers(decl).isNotEmpty;
      final prefix = (!hasMembers && semicolon == null) ? ';\n' : '\n';
      final helperCode = _buildRevertedEnhancedHelpers(target);
      edits.add(TextEdit(rightBracket.offset, 0, '$prefix$helperCode'));
    }
  }

  static String _buildRevertedEnhancedHelpers(_EnumRevertTarget target) {
    final buf = StringBuffer();
    final name = target.publicName;
    final constNames = target.constNames;
    final rawValues = target.rawValues;

    String hexOf(String c) =>
        '0x${rawValues[c]!.toRadixString(16).toUpperCase().padLeft(8, '0')}';

    buf.writeln('  int get rawValue => switch (this) {');
    for (final c in constNames) {
      buf.writeln('        $c => ${hexOf(c)},');
    }
    buf.writeln('      };');
    buf.writeln();
    buf.writeln('  bool get isValid => true;');
    buf.writeln('  int toJson() => rawValue;');
    buf.writeln('  static int toJsonValue($name value) => value.rawValue;');
    buf.writeln(
        '  static $name? fromJson(int rawValue) => tryFromRawValue(rawValue);');
    buf.writeln(
        '  static $name? tryFromRawValue(int rawValue) => switch (rawValue) {');
    for (final c in constNames) {
      buf.writeln('        ${hexOf(c)} => $c,');
    }
    buf.writeln('        _ => null,');
    buf.writeln('      };');
    buf.writeln('  static $name fromRawValue(int rawValue) =>');
    buf.writeln("      tryFromRawValue(rawValue) ?? (throw StateError(''));");
    buf.writeln('  String get debugName => name;');
    buf.writeln();
    buf.writeln('  R when<R>({');
    for (final c in constNames) {
      buf.writeln('    required R Function() $c,');
    }
    buf.writeln('  }) =>');
    buf.writeln('      switch (this) {');
    for (final c in constNames) {
      buf.writeln('        $c => $c(),');
    }
    buf.writeln('      };');
    buf.writeln();
    buf.writeln('  R maybeWhen<R>({');
    for (final c in constNames) {
      buf.writeln('    R Function()? $c,');
    }
    buf.writeln('    required R Function() orElse,');
    buf.writeln('  }) =>');
    buf.writeln('      switch (this) {');
    for (final c in constNames) {
      buf.writeln('        $c when $c != null => $c(),');
    }
    buf.writeln('        _ => orElse(),');
    buf.writeln('      };');

    return buf.toString();
  }

  static void _addRevertHeaderCleanupEdits(
    _ParsedFile pf, {
    required bool dryRun,
    required List<TextEdit> edits,
    required List<String> deletedFiles,
    required List<String> notes,
  }) {
    final content = pf.content;
    final dir = p.dirname(pf.file.path);
    final base = p.basenameWithoutExtension(pf.file.path);
    final partFileName = '$base.g.dart';
    final gFile = File(p.join(dir, partFileName));

    // Remove stealth_enum import.
    for (final d in pf.unit.directives) {
      if (d is ImportDirective &&
          d.uri.stringValue == 'package:stealth_enum/stealth_enum.dart') {
        var end = d.end;
        if (end < content.length && content[end] == '\n') end++;
        edits.add(TextEdit(d.offset, end - d.offset, ''));
      }
    }

    // Check if .g.dart is solely owned by StealthEnumGenerator.
    var canDeleteGFile = false;
    if (gFile.existsSync()) {
      final gContent = gFile.readAsStringSync();
      final generatorHeaders = RegExp(r'^// (\w+Generator)\b', multiLine: true)
          .allMatches(gContent)
          .map((m) => m.group(1)!)
          .toSet();
      if (generatorHeaders.isEmpty ||
          (generatorHeaders.length == 1 &&
              generatorHeaders.contains('StealthEnumGenerator'))) {
        canDeleteGFile = true;
      } else {
        notes.add(
          'Kept $partFileName because it also contains output from '
          '${generatorHeaders.where((h) => h != 'StealthEnumGenerator').join(', ')}. '
          'Run `dart run build_runner build` to refresh it.',
        );
      }
    } else {
      canDeleteGFile = true;
    }

    if (canDeleteGFile) {
      for (final d in pf.unit.directives) {
        if (d is PartDirective && d.uri.stringValue == partFileName) {
          var end = d.end;
          if (end < content.length && content[end] == '\n') end++;
          edits.add(TextEdit(d.offset, end - d.offset, ''));
        }
      }
      if (gFile.existsSync()) {
        deletedFiles.add(gFile.path);
        if (!dryRun) {
          gFile.deleteSync();
        }
      }
    }

    // Remove exact ignore_for_file header added by migrate if present.
    const ignoreLine = '// ignore_for_file: unused_element, unused_field';
    final idx = content.indexOf(ignoreLine);
    if (idx != -1) {
      var end = idx + ignoreLine.length;
      while (end < content.length && content[end] == '\n') {
        end++;
      }
      edits.add(TextEdit(idx, end - idx, ''));
    }
  }
}

class _ParsedFile {
  final File file;
  final String content;
  final CompilationUnit unit;

  const _ParsedFile(this.file, this.content, this.unit);
}

class _EnumMigrationTarget {
  final String filePath;
  final EnumDeclaration declaration;
  final String publicName;
  final String privateName;
  final List<String> constants;
  bool needsGenerateName;

  _EnumMigrationTarget({
    required this.filePath,
    required this.declaration,
    required this.publicName,
    required this.privateName,
    required this.constants,
    required this.needsGenerateName,
  });
}

class _EnumRevertTarget {
  final String filePath;
  final EnumDeclaration declaration;
  final Annotation stealthAnnotation;
  final String sourceName;
  final String publicName;
  final List<EnumConstantDeclaration> constants;
  final List<String> constNames;
  final Map<String, int> rawValues;

  const _EnumRevertTarget({
    required this.filePath,
    required this.declaration,
    required this.stealthAnnotation,
    required this.sourceName,
    required this.publicName,
    required this.constants,
    required this.constNames,
    required this.rawValues,
  });
}

class _NameUsageVisitor extends RecursiveAstVisitor<void> {
  final Set<String> targetEnums;
  final Set<String> enumsUsingName = {};
  final Map<String, String> _varTypes = {};

  _NameUsageVisitor(this.targetEnums);

  @override
  void visitVariableDeclarationList(VariableDeclarationList node) {
    final t = node.type;
    if (t is NamedType) {
      final typeName = namedTypeTokenCompat(t)?.lexeme;
      if (typeName != null && targetEnums.contains(typeName)) {
        for (final v in node.variables) {
          _varTypes[v.name.lexeme] = typeName;
        }
      }
    } else {
      for (final v in node.variables) {
        final init = v.initializer;
        if (init is PrefixedIdentifier &&
            targetEnums.contains(init.prefix.name)) {
          _varTypes[v.name.lexeme] = init.prefix.name;
        }
      }
    }
    super.visitVariableDeclarationList(node);
  }

  @override
  void visitForStatement(ForStatement node) {
    final loop = node.forLoopParts;
    if (loop is ForEachPartsWithDeclaration) {
      final iterable = loop.iterable;
      if (iterable is PrefixedIdentifier &&
          iterable.identifier.name == 'values' &&
          targetEnums.contains(iterable.prefix.name)) {
        _varTypes[loop.loopVariable.name.lexeme] = iterable.prefix.name;
      }
    }
    super.visitForStatement(node);
  }

  @override
  void visitFormalParameterList(FormalParameterList node) {
    for (final dynamic p in node.parameters) {
      dynamic actual = p;
      try {
        final inner = actual.parameter;
        if (inner != null) actual = inner;
      } catch (_) {}
      try {
        final dynamic t = actual.type;
        if (t is NamedType) {
          final typeName = namedTypeTokenCompat(t)?.lexeme;
          if (typeName != null && targetEnums.contains(typeName)) {
            final n = actual.name?.lexeme as String?;
            if (n != null) _varTypes[n] = typeName;
          }
        }
      } catch (_) {}
    }
    super.visitFormalParameterList(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (node.identifier.name == 'name') {
      final enumName = _varTypes[node.prefix.name];
      if (enumName != null) enumsUsingName.add(enumName);
    }
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (node.propertyName.name == 'name') {
      final target = node.target;
      if (target is PrefixedIdentifier &&
          targetEnums.contains(target.prefix.name)) {
        enumsUsingName.add(target.prefix.name);
      } else if (target is SimpleIdentifier) {
        final enumName = _varTypes[target.name];
        if (enumName != null) enumsUsingName.add(enumName);
      }
    }
    super.visitPropertyAccess(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.target;
    if (target is PrefixedIdentifier &&
        target.identifier.name == 'values' &&
        targetEnums.contains(target.prefix.name)) {
      if (node.methodName.name == 'byName' ||
          node.methodName.name == 'tryByName' ||
          node.methodName.name == 'asNameMap') {
        enumsUsingName.add(target.prefix.name);
      }
      // Bind closure parameter types for `Enum.values.firstWhere((e) => e.name == ...)`
      for (final arg in node.argumentList.arguments) {
        final expr = namedArgumentParts(arg)?.expression ??
            (arg is Expression ? arg : null);
        if (expr is FunctionExpression) {
          final params = expr.parameters?.parameters;
          if (params != null && params.isNotEmpty) {
            final dynamic first = params.first;
            try {
              final paramName = first.name?.lexeme as String?;
              if (paramName != null) {
                _varTypes[paramName] = target.prefix.name;
              }
            } catch (_) {}
          }
        }
      }
    }
    super.visitMethodInvocation(node);
  }
}

class _EnumSelfRenameVisitor extends RecursiveAstVisitor<void> {
  final String sourceName;
  final String targetName;
  final int declOffset;
  final int declEnd;
  final List<TextEdit> edits = [];

  _EnumSelfRenameVisitor({
    required this.sourceName,
    required this.targetName,
    required this.declOffset,
    required this.declEnd,
  });

  @override
  void visitEnumDeclaration(EnumDeclaration node) {
    if (node.offset == declOffset) {
      final token = enumDeclarationNameToken(node);
      if (token.lexeme == sourceName) {
        edits.add(TextEdit(token.offset, token.length, targetName));
      }
    }
    super.visitEnumDeclaration(node);
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) {
    final dynamic d = node;
    try {
      final dynamic returnType = d.returnType;
      if (returnType is SimpleIdentifier && returnType.name == sourceName) {
        edits.add(TextEdit(returnType.offset, returnType.length, targetName));
      }
    } catch (_) {}
    try {
      final dynamic typeName = d.typeName;
      if (typeName is SimpleIdentifier && typeName.name == sourceName) {
        edits.add(TextEdit(typeName.offset, typeName.length, targetName));
      }
    } catch (_) {}
    super.visitConstructorDeclaration(node);
  }

  @override
  void visitNamedType(NamedType node) {
    final token = namedTypeTokenCompat(node);
    if (token != null &&
        token.lexeme == sourceName &&
        node.offset >= declOffset &&
        node.end <= declEnd) {
      edits.add(TextEdit(token.offset, token.length, targetName));
    }
    super.visitNamedType(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name == sourceName &&
        node.offset >= declOffset &&
        node.end <= declEnd) {
      final parent = node.parent;
      final isRightHandProperty =
          (parent is PropertyAccess && parent.propertyName == node) ||
              (parent is PrefixedIdentifier && parent.identifier == node) ||
              (parent is MethodInvocation &&
                  parent.methodName == node &&
                  parent.target != null);
      if (!isRightHandProperty) {
        edits.add(TextEdit(node.offset, node.length, targetName));
      }
    }
    super.visitSimpleIdentifier(node);
  }
}

class _SwitchMigrationVisitor extends RecursiveAstVisitor<void> {
  final Map<String, _EnumMigrationTarget> enumsByName;
  final bool useWhen;
  final List<String> warnings;
  final String filePath;
  final List<TextEdit> edits = [];

  _SwitchMigrationVisitor({
    required this.enumsByName,
    required this.useWhen,
    required this.warnings,
    required this.filePath,
  });

  @override
  void visitSwitchExpression(SwitchExpression node) {
    final enclosingEnum = node.thisOrAncestorOfType<EnumDeclaration>();
    if (enclosingEnum != null &&
        enumsByName.containsKey(enumDeclarationName(enclosingEnum))) {
      super.visitSwitchExpression(node);
      return;
    }
    final matchedEnum = _detectSwitchEnumExpr(
        node.cases.map((c) => c.guardedPattern.pattern).toList());
    if (matchedEnum != null) {
      final hasWildcard = node.cases.any(
        (c) =>
            c.guardedPattern.whenClause == null &&
            c.guardedPattern.pattern is WildcardPattern,
      );
      if (useWhen &&
          !hasWildcard &&
          _canRewriteCasesToWhen(node, matchedEnum)) {
        final args = <String>[];
        for (final c in node.cases) {
          final constName = _extractPrefixedConst(
            c.guardedPattern.pattern,
            matchedEnum.publicName,
          )!;
          args.add('$constName: () => ${c.expression.toSource()}');
        }
        edits.add(
          TextEdit(
            node.offset,
            node.length,
            '${node.expression.toSource()}.when(${args.join(', ')})',
          ),
        );
        return;
      } else if (!hasWildcard) {
        final hasCases = node.cases.isNotEmpty;
        final hasTrailingComma =
            hasCases && node.cases.last.endToken.next?.lexeme == ',';
        final insertOffset = hasTrailingComma
            ? node.cases.last.endToken.next!.end
            : (hasCases ? node.cases.last.end : node.leftBracket.end);
        final comma = hasCases && !hasTrailingComma ? ',' : '';
        edits.add(
          TextEdit(
            insertOffset,
            0,
            "$comma _ => throw StateError('')",
          ),
        );
      }
    }
    super.visitSwitchExpression(node);
  }

  @override
  void visitSwitchStatement(SwitchStatement node) {
    final enclosingEnum = node.thisOrAncestorOfType<EnumDeclaration>();
    if (enclosingEnum != null &&
        enumsByName.containsKey(enumDeclarationName(enclosingEnum))) {
      super.visitSwitchStatement(node);
      return;
    }
    final patterns = <Object>[];
    var hasDefault = false;
    for (final m in node.members) {
      if (m is SwitchDefault) {
        hasDefault = true;
      } else if (m is SwitchPatternCase) {
        if (m.guardedPattern.whenClause == null &&
            m.guardedPattern.pattern is WildcardPattern) {
          hasDefault = true;
        }
        patterns.add(m.guardedPattern.pattern);
      } else if (m is SwitchCase) {
        final expr = m.expression;
        if (expr is PrefixedIdentifier) {
          final target = enumsByName[expr.prefix.name];
          if (target != null) {
            patterns.add(_SyntheticPatternRef(target.publicName));
          }
        }
      }
    }
    final matchedEnum = _detectSwitchEnumExprFromPatternsOrRefs(patterns);
    if (matchedEnum != null && !hasDefault) {
      edits.add(
        TextEdit(
          node.rightBracket.offset,
          0,
          "  default:\n      throw StateError('');\n  ",
        ),
      );
    }
    super.visitSwitchStatement(node);
  }

  _EnumMigrationTarget? _detectSwitchEnumExpr(List<DartPattern> patterns) =>
      _detectSwitchEnumExprFromPatternsOrRefs(patterns);

  _EnumMigrationTarget? _detectSwitchEnumExprFromPatternsOrRefs(
    List<Object> patterns,
  ) {
    for (final p in patterns) {
      if (p is _SyntheticPatternRef) {
        return enumsByName[p.enumName];
      }
      if (p is DartPattern) {
        final enumName = _findReferencedEnumName(p);
        if (enumName != null && enumsByName.containsKey(enumName)) {
          return enumsByName[enumName];
        }
      }
    }
    return null;
  }

  bool _canRewriteCasesToWhen(
    SwitchExpression node,
    _EnumMigrationTarget target,
  ) {
    final seen = <String>{};
    for (final c in node.cases) {
      if (c.guardedPattern.whenClause != null) return false;
      final constName = _extractPrefixedConst(
        c.guardedPattern.pattern,
        target.publicName,
      );
      if (constName == null) return false;
      seen.add(constName);
    }
    return seen.length == target.constants.length &&
        target.constants.every(seen.contains);
  }

  static String? _extractPrefixedConst(DartPattern pattern, String enumName) {
    if (pattern is ConstantPattern) {
      final expr = pattern.expression;
      if (expr is PrefixedIdentifier && expr.prefix.name == enumName) {
        return expr.identifier.name;
      }
    }
    return null;
  }

  String? _findReferencedEnumName(DartPattern pattern) {
    if (pattern is ConstantPattern) {
      final expr = pattern.expression;
      if (expr is PrefixedIdentifier &&
          enumsByName.containsKey(expr.prefix.name)) {
        return expr.prefix.name;
      }
    } else if (pattern is LogicalOrPattern) {
      return _findReferencedEnumName(pattern.leftOperand) ??
          _findReferencedEnumName(pattern.rightOperand);
    }
    return null;
  }
}

class _SyntheticPatternRef {
  final String enumName;
  const _SyntheticPatternRef(this.enumName);
}

class _WhenToSwitchVisitor extends RecursiveAstVisitor<void> {
  final Map<String, _EnumRevertTarget> targetsByPublicName;
  final String sourceCode;
  final List<TextEdit> edits = [];

  _WhenToSwitchVisitor({
    required this.targetsByPublicName,
    required this.sourceCode,
  });

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'when' && node.target != null) {
      final args = node.argumentList.arguments;
      final namedArgs = args
          .map(namedArgumentParts)
          .whereType<({String name, Expression expression})>()
          .toList();
      if (args.isNotEmpty && namedArgs.length == args.length) {
        final argNames = namedArgs.map((a) => a.name).toSet();
        final matched = targetsByPublicName.values.where(
          (t) =>
              t.constNames.length == argNames.length &&
              t.constNames.every(argNames.contains),
        );
        if (matched.length == 1) {
          final targetEnum = matched.first;
          final cases = <String>[];
          var allSimple = true;
          for (final arg in namedArgs) {
            final expr = arg.expression;
            if (expr is FunctionExpression &&
                expr.parameters?.parameters.isEmpty == true) {
              if (expr.body is ExpressionFunctionBody) {
                final body = expr.body as ExpressionFunctionBody;
                final bodySrc = sourceCode.substring(
                    body.expression.offset, body.expression.end);
                cases.add('${targetEnum.publicName}.${arg.name} => $bodySrc');
              } else if (expr.body is BlockFunctionBody) {
                final stmts = (expr.body as BlockFunctionBody).block.statements;
                if (stmts.length == 1 &&
                    stmts.first is ReturnStatement &&
                    (stmts.first as ReturnStatement).expression != null) {
                  final retExpr = (stmts.first as ReturnStatement).expression!;
                  final bodySrc =
                      sourceCode.substring(retExpr.offset, retExpr.end);
                  cases.add('${targetEnum.publicName}.${arg.name} => $bodySrc');
                } else {
                  allSimple = false;
                  break;
                }
              } else {
                allSimple = false;
                break;
              }
            } else {
              allSimple = false;
              break;
            }
          }
          if (allSimple) {
            final targetSrc =
                sourceCode.substring(node.target!.offset, node.target!.end);
            edits.add(
              TextEdit(
                node.offset,
                node.length,
                'switch ($targetSrc) { ${cases.join(', ')} }',
              ),
            );
            return;
          }
        }
      }
    }
    super.visitMethodInvocation(node);
  }
}

class _SwitchCheckVisitor extends RecursiveAstVisitor<void> {
  final Map<String, DiscoveredStealthEnum> enumsByPublicName;
  final String content;
  final String filePath;
  final bool requireExhaustiveAll;
  final List<StealthCheckIssue> issues;

  _SwitchCheckVisitor({
    required this.enumsByPublicName,
    required this.content,
    required this.filePath,
    required this.requireExhaustiveAll,
    required this.issues,
  });

  @override
  void visitSwitchExpression(SwitchExpression node) {
    final matchedEnums = <String>{};
    final coveredConstants = <String>{};
    var hasWildcard = false;
    var hasFailClosedThrow = false;

    for (final c in node.cases) {
      final p = c.guardedPattern.pattern;
      if (c.guardedPattern.whenClause == null && p is WildcardPattern) {
        hasWildcard = true;
        if (_isThrowStateErrorExpr(c.expression)) {
          hasFailClosedThrow = true;
        }
      } else {
        _collectPatternConstants(p, matchedEnums, coveredConstants);
      }
    }

    if (matchedEnums.length == 1) {
      final info = enumsByPublicName[matchedEnums.first]!;
      final line = StealthCliEngine.parsedLineOf(content, node.offset);
      final missing =
          info.constants.where((c) => !coveredConstants.contains(c)).toList();

      if (missing.isNotEmpty && (hasFailClosedThrow || requireExhaustiveAll)) {
        issues.add(
          StealthCheckIssue(
            severity: 'error',
            filePath: filePath,
            line: line,
            message:
                'Non-exhaustive switch over ${info.publicName}: missing case(s) ${missing.join(', ')}.',
          ),
        );
      }
      if (!hasWildcard) {
        issues.add(
          StealthCheckIssue(
            severity: 'warning',
            filePath: filePath,
            line: line,
            message:
                'Switch over ${info.publicName} has no fail-closed wildcard branch (_ => throw StateError(\'\')).',
          ),
        );
      }
    }
    super.visitSwitchExpression(node);
  }

  @override
  void visitSwitchStatement(SwitchStatement node) {
    final matchedEnums = <String>{};
    final coveredConstants = <String>{};
    var hasDefault = false;
    var hasFailClosedThrow = false;

    for (final m in node.members) {
      if (m is SwitchDefault) {
        hasDefault = true;
        if (m.statements.any(_isThrowStateErrorStmt)) {
          hasFailClosedThrow = true;
        }
      } else if (m is SwitchPatternCase) {
        final p = m.guardedPattern.pattern;
        if (m.guardedPattern.whenClause == null && p is WildcardPattern) {
          hasDefault = true;
          if (m.statements.any(_isThrowStateErrorStmt)) {
            hasFailClosedThrow = true;
          }
        } else {
          _collectPatternConstants(p, matchedEnums, coveredConstants);
        }
      } else if (m is SwitchCase) {
        final expr = m.expression;
        if (expr is PrefixedIdentifier &&
            enumsByPublicName.containsKey(expr.prefix.name)) {
          matchedEnums.add(expr.prefix.name);
          coveredConstants.add(expr.identifier.name);
        }
      }
    }

    if (matchedEnums.length == 1) {
      final info = enumsByPublicName[matchedEnums.first]!;
      final line = StealthCliEngine.parsedLineOf(content, node.offset);
      final missing =
          info.constants.where((c) => !coveredConstants.contains(c)).toList();

      if (missing.isNotEmpty && (hasFailClosedThrow || requireExhaustiveAll)) {
        issues.add(
          StealthCheckIssue(
            severity: 'error',
            filePath: filePath,
            line: line,
            message:
                'Non-exhaustive switch statement over ${info.publicName}: missing case(s) ${missing.join(', ')}.',
          ),
        );
      }
      if (!hasDefault) {
        issues.add(
          StealthCheckIssue(
            severity: 'warning',
            filePath: filePath,
            line: line,
            message:
                'Switch statement over ${info.publicName} has no fail-closed default branch (default: throw StateError(\'\');).',
          ),
        );
      }
    }
    super.visitSwitchStatement(node);
  }

  void _collectPatternConstants(
    DartPattern pattern,
    Set<String> matchedEnums,
    Set<String> coveredConstants,
  ) {
    if (pattern is ConstantPattern) {
      final expr = pattern.expression;
      if (expr is PrefixedIdentifier &&
          enumsByPublicName.containsKey(expr.prefix.name)) {
        matchedEnums.add(expr.prefix.name);
        coveredConstants.add(expr.identifier.name);
      }
    } else if (pattern is LogicalOrPattern) {
      _collectPatternConstants(
          pattern.leftOperand, matchedEnums, coveredConstants);
      _collectPatternConstants(
          pattern.rightOperand, matchedEnums, coveredConstants);
    }
  }

  static bool _isThrowStateErrorExpr(Expression expr) {
    if (expr is ThrowExpression) {
      final thrown = expr.expression;
      if (thrown is InstanceCreationExpression) {
        return namedTypeTokenCompat(thrown.constructorName.type)?.lexeme ==
            'StateError';
      }
      if (thrown is MethodInvocation) {
        return thrown.methodName.name == 'StateError';
      }
    }
    return false;
  }

  static bool _isThrowStateErrorStmt(Statement stmt) {
    if (stmt is ExpressionStatement) {
      return _isThrowStateErrorExpr(stmt.expression);
    }
    return false;
  }
}
