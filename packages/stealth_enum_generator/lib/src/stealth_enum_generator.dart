import 'dart:convert';
import 'package:analyzer/dart/element/element.dart';
import 'package:build/build.dart';
import 'package:crypto/crypto.dart';
import 'package:source_gen/source_gen.dart';
import 'package:stealth_enum/stealth_enum.dart';
import 'package:stealth_enum_generator/src/ast_compat.dart';
import 'package:stealth_enum_generator/src/enhanced_enum_extractor.dart';
import 'package:stealth_enum_generator/src/xor_obfuscator.dart';

/// Generates a zero-cost Dart 3 `extension type` for each `@StealthEnum`
/// annotated private enum.
///
/// ### v3.0.0 Capabilities & Security Design
/// * Values are derived using **HMAC-SHA256** keyed with an optional user-supplied
///   secret [StealthEnum.key], [StealthEnum.seed], or default salt over `'$publicName::$fieldName'`.
/// * Supports **Enhanced Enums**: `final` instance fields, `const` constructors,
///   custom getters, methods, operators, and static members declared on the private
///   source enum are synthesized directly onto the generated extension type.
/// * Supports familiar standard enum APIs:
///   * `.index` (tree-shaken in AOT unless called)
///   * `.debugName` (`assert()`-guarded, stripped in release/profile AOT binaries)
///   * Optional `.name`, `values.byName()`, `tryByName()`, `asNameMap()` stored as
///     HMAC-keyed XOR byte arrays by default (`obfuscateNames: true`)
///   * `toJsonValue` static helper alongside `toJson()` / `fromJson(int)`
/// * Every case in `.when()` matches an explicit hex constant. The wildcard `_`
///   branch fails closed by throwing `StateError('')` without leaking strings.
class StealthEnumGenerator extends GeneratorForAnnotation<StealthEnum> {
  /// Default secret key supplied via builder options (`build.yaml`) or environment.
  final String? defaultKey;

  /// Whether a secret key is strictly required. If true and no secret key is provided
  /// (neither on the annotation nor via builder config / environment), code generation fails.
  final bool requireKey;

  /// Whether plain-text string options (`generateLabel: true`,
  /// `obfuscateNames: false`, or `obfuscateStringFields: false` on string fields)
  /// are strictly forbidden at build time.
  final bool forbidPlaintextStrings;

  /// Creates a [StealthEnumGenerator] instance.
  const StealthEnumGenerator({
    this.defaultKey,
    this.requireKey = false,
    this.forbidPlaintextStrings = false,
  });

  static const Set<String> _reservedNames = {
    'when',
    'maybeWhen',
    'rawValue',
    'values',
    'isValid',
    'fromRawValue',
    'tryFromRawValue',
    'fromJson',
    'toJson',
    'toJsonValue',
    'label',
    'byLabel',
    'orElse',
    'index',
    'name',
    'debugName',
  };

  static const Set<String> _publicPlaceholders = {
    'your-project-secret-salt-here-or-env',
    'YOUR_HIGH_ENTROPY_BUILD_SECRET',
    'REPLACE_WITH_SECRET',
    'REPLACE_WITH_YOUR_SECRET',
    'CHANGEME',
    'CHANGE_ME',
  };

  static const List<String> _placeholderPatterns = [
    'replace_with_secret',
    'replace-with-secret',
    'your-project-secret',
    'your_project_secret',
    'your_high_entropy_build_secret',
    'change_me',
    'changeme',
  ];

  @override
  Future<String> generateForAnnotatedElement(
    Element element,
    ConstantReader annotation,
    BuildStep buildStep,
  ) async {
    // ── Validation ────────────────────────────────────────────────────────────
    if (element is! EnumElement) {
      throw InvalidGenerationSourceError(
        '@StealthEnum can only be applied to an enum declaration.',
        element: element,
        todo: 'Remove @StealthEnum from non-enum element.',
      );
    }

    final EnumElement enumEl = element;
    final String sourceName =
        elementNameCompat(enumEl) ?? enumEl.displayName; // e.g. '_UserFlow'

    // Enforce private enum declaration to guarantee AOT tree-shaking
    if (!sourceName.startsWith('_')) {
      throw InvalidGenerationSourceError(
        '@StealthEnum can only be applied to private enum declarations starting with a leading underscore (e.g. "_$sourceName").\n'
        'Public enums are preserved in Dart AOT binaries to support .name and reflection, defeating obfuscation.\n'
        'Rename the enum to "_$sourceName" so the Dart compiler can completely tree-shake the original enum metadata.',
        element: element,
        todo: 'Add a leading underscore to the enum name: "_$sourceName".',
      );
    }

    // Determine the public generated name.
    final String? nameOverride = annotation.peek('name')?.stringValue;
    final String publicName = nameOverride ?? sourceName.substring(1);

    final bool generateWhen =
        annotation.peek('generateWhen')?.boolValue ?? true;
    final bool generateLabel =
        annotation.peek('generateLabel')?.boolValue ?? false;
    final bool generateIndex =
        annotation.peek('generateIndex')?.boolValue ?? true;
    final bool generateName =
        annotation.peek('generateName')?.boolValue ?? false;
    final bool obfuscateNames =
        annotation.peek('obfuscateNames')?.boolValue ?? true;
    final bool generateDebugName =
        annotation.peek('generateDebugName')?.boolValue ?? true;
    final bool obfuscateStringFields =
        annotation.peek('obfuscateStringFields')?.boolValue ?? true;

    final int? seedOverride = annotation.peek('seed')?.intValue;
    final String? rawKeyOverride =
        annotation.peek('key')?.stringValue ?? defaultKey;
    final String? keyOverride =
        (rawKeyOverride != null && rawKeyOverride.trim().isNotEmpty)
            ? rawKeyOverride.trim()
            : null;

    if (forbidPlaintextStrings) {
      if (generateLabel) {
        throw InvalidGenerationSourceError(
          'Enum "$publicName" has generateLabel: true, which is forbidden when forbid_plaintext_strings is enabled.',
          element: element,
          todo: 'Use generateName: true (with obfuscateNames: true) instead.',
        );
      }
      if (generateName && !obfuscateNames) {
        throw InvalidGenerationSourceError(
          'Enum "$publicName" has generateName: true with obfuscateNames: false, which is forbidden when forbid_plaintext_strings is enabled.',
          element: element,
          todo: 'Remove obfuscateNames: false so names remain XOR-obfuscated.',
        );
      }
    }

    // ── Extract enum constants ────────────────────────────────────────────────
    final List<FieldElement> constants =
        enumEl.fields.where((f) => f.isEnumConstant).toList();

    if (constants.isEmpty) {
      throw InvalidGenerationSourceError(
        '@StealthEnum enum must have at least one constant.',
        element: element,
      );
    }

    final bool allExplicit =
        constants.every((f) => _readExplicitValue(f) != null);

    if (!allExplicit) {
      if (requireKey && keyOverride == null) {
        throw InvalidGenerationSourceError(
          'Enum "$publicName" requires a secret key for cryptographic security, but none was provided.\n'
          'Provide a key via @StealthEnum(key: "secret"), build.yaml (options: {key: "secret"}), '
          'or the STEALTH_ENUM_KEY environment variable.',
          element: element,
          todo: 'Provide a high-entropy secret key or remove require_key.',
        );
      }

      if (keyOverride != null) {
        final normalizedKey = keyOverride.trim().toLowerCase();
        final isPlaceholder = _publicPlaceholders
                .any((p) => p.trim().toLowerCase() == normalizedKey) ||
            _placeholderPatterns
                .any((pattern) => normalizedKey.contains(pattern)) ||
            normalizedKey.startsWith('replace_with_') ||
            normalizedKey.startsWith('replace-with-');
        if (isPlaceholder) {
          throw InvalidGenerationSourceError(
            'Enum "$publicName" is configured with a documented public placeholder or example key ("$keyOverride").\n'
            'Do not use README/documentation example keys or derivative placeholders in actual code. '
            'Generate a private random key: python3 -c "import secrets;print(secrets.token_urlsafe(24))"',
            element: element,
            todo:
                'Replace the placeholder with a secure high-entropy secret key.',
          );
        }

        if (requireKey && keyOverride.length < 24) {
          throw InvalidGenerationSourceError(
            'Enum "$publicName" has require_key enabled, but the provided key is only ${keyOverride.length} characters long.\n'
            'Keys must be at least 24 characters to prevent offline dictionary confirmation.',
            element: element,
            todo:
                'Provide a key with at least 24 characters (e.g. via python3 -c "import secrets;print(secrets.token_urlsafe(24))").',
          );
        }

        if (keyOverride.length < 24) {
          log.warning(
            'stealth_enum: key for "$publicName" is under 24 chars; '
            'use python3 -c "import secrets;print(secrets.token_urlsafe(24))"',
          );
        }
      } else if (seedOverride != null) {
        log.warning(
          'stealth_enum: Enum "$publicName" is using a 32-bit integer seed. '
          'Seeds have low entropy (~1.7h search space); for cryptographic secrecy against dictionary recovery, '
          'provide a secret key via @StealthEnum(key: "..."), build.yaml, or STEALTH_ENUM_KEY.',
        );
      } else {
        log.warning(
          'stealth_enum: Enum "$publicName" is using the public default salt. '
          'For cryptographic security against dictionary recovery, provide a secret key '
          'via @StealthEnum(key: "..."), build.yaml, or STEALTH_ENUM_KEY.',
        );
      }
    }

    // Validate that constant names do not collide with generated member names
    for (final field in constants) {
      final fieldName = elementNameCompat(field) ?? field.displayName;
      if (_reservedNames.contains(fieldName)) {
        throw InvalidGenerationSourceError(
          'Enum constant "$fieldName" in enum "$publicName" collides with a generated extension type member or parameter.\n'
          'Reserved names: ${_reservedNames.join(', ')}.',
          element: field,
          todo:
              'Rename the constant "$fieldName" to avoid collision with generated members.',
        );
      }
    }

    // ── Extract enhanced enum members (fields, getters, methods, static) ─────
    String sourceCode = '';
    try {
      sourceCode = await buildStep.readAsString(buildStep.inputId);
    } catch (_) {}

    final enhanced = sourceCode.isNotEmpty
        ? EnhancedEnumExtractor.extract(
            enumEl: enumEl,
            sourceCode: sourceCode,
            sourceName: sourceName,
            publicName: publicName,
            constants: constants,
            reservedNames: _reservedNames,
            obfuscateStringFields: obfuscateStringFields,
            keyOverride: keyOverride,
            seedOverride: seedOverride,
          )
        : EnhancedEnumMembers.empty;

    for (final warning in enhanced.warnings) {
      log.warning(warning);
    }

    if (forbidPlaintextStrings &&
        !obfuscateStringFields &&
        enhanced.instanceFields.any((f) => f.typeSource == 'String')) {
      throw InvalidGenerationSourceError(
        'Enum "$publicName" sets obfuscateStringFields: false on String fields, which is forbidden when forbid_plaintext_strings is enabled.',
        element: element,
        todo: 'Remove obfuscateStringFields: false.',
      );
    }

    // ── Generate collision-free 32-bit hex values ─────────────────────────────
    final List<String> fieldNames =
        constants.map((f) => elementNameCompat(f) ?? f.displayName).toList();
    final Map<String, int> valueMap = _generateValues(
      publicName,
      constants,
      keyOverride,
      seedOverride,
    );

    // ── Emit code ─────────────────────────────────────────────────────────────
    final buffer = StringBuffer();
    _writeExtensionType(
      buffer,
      publicName: publicName,
      fieldNames: fieldNames,
      valueMap: valueMap,
      generateWhen: generateWhen,
      generateLabel: generateLabel,
      generateIndex: generateIndex,
      generateName: generateName,
      obfuscateNames: obfuscateNames,
      generateDebugName: generateDebugName,
      enhanced: enhanced,
      keyOverride: keyOverride,
      seedOverride: seedOverride,
      emitFingerprint: !allExplicit,
    );
    return buffer.toString();
  }

  // ---------------------------------------------------------------------------
  // Hash & Value generation
  // ---------------------------------------------------------------------------

  static int? _readExplicitValue(FieldElement field) {
    for (final dynamic item in elementMetadataCompat(field)) {
      if (item is ElementAnnotation) {
        final value = item.computeConstantValue();
        if (value != null &&
            elementNameCompat(value.type?.element) == 'StealthValue') {
          return value.getField('value')?.toIntValue();
        }
      }
    }
    return null;
  }

  /// Normalizes a 32-bit integer into the positive hex range [0x10000000 .. 0x7FFFFFFF].
  static int _toPositive32(int hash) {
    final positive = hash & 0x7FFFFFFF;
    if (positive < 0x10000000) {
      return positive + 0x10000000;
    }
    return positive;
  }

  /// Formats an integer as a clean 8-character uppercase hexadecimal constant.
  static String _formatHex(int value) =>
      '0x${value.toRadixString(16).toUpperCase().padLeft(8, '0')}';

  /// Computes a cryptographically keyed 32-bit integer for a given constant using HMAC-SHA256.
  static int _computeKeyedHash(
    String publicName,
    String fieldName, {
    String? keyOverride,
    int? seedOverride,
  }) {
    final List<int> keyBytes = StealthXorObfuscator.resolveKeyBytes(
      keyOverride: keyOverride,
      seedOverride: seedOverride,
    );

    final hmac = Hmac(sha256, keyBytes);
    final digest = hmac.convert(utf8.encode('$publicName::$fieldName'));
    final bytes = digest.bytes;
    final raw = ((bytes[0] & 0xFF) << 24) |
        ((bytes[1] & 0xFF) << 16) |
        ((bytes[2] & 0xFF) << 8) |
        (bytes[3] & 0xFF);
    return _toPositive32(raw);
  }

  Map<String, int> _generateValues(
    String publicName,
    List<FieldElement> constants,
    String? keyOverride,
    int? seedOverride,
  ) {
    final usedValues = <int>{};
    final explicitValues = <String, int>{};
    final result = <String, int>{};

    // 1. Pass 1: Collect and validate explicit @StealthValue annotations
    for (final field in constants) {
      final fieldName = elementNameCompat(field) ?? field.displayName;
      final explicitValue = _readExplicitValue(field);
      if (explicitValue != null) {
        if (explicitValue < 0 || explicitValue > 0xFFFFFFFF) {
          throw InvalidGenerationSourceError(
            '@StealthValue($explicitValue) on constant "$fieldName" in enum "$publicName" is invalid. '
            'Values must be positive 32-bit unsigned integers between 0x0 and 0xFFFFFFFF.',
            element: field,
            todo:
                'Specify a positive 32-bit integer, e.g. @StealthValue(0x10000001).',
          );
        }
        if (explicitValue < 0x1000) {
          throw InvalidGenerationSourceError(
            '@StealthValue($explicitValue) on constant "$fieldName" in enum "$publicName" is too small. '
            'Values below 0x1000 defeat reverse-engineering resistance by creating low sequential jump tables. '
            'Use high-entropy constants (>= 0x10000).',
            element: field,
            todo:
                'Choose a high-entropy hex constant, e.g. @StealthValue(0x10000001).',
          );
        }
        if (usedValues.contains(explicitValue)) {
          throw InvalidGenerationSourceError(
            'Duplicate @StealthValue(${_formatHex(explicitValue)}) '
            'found on constant "$fieldName" in enum "$publicName". All values must be unique.',
            element: field,
          );
        }
        usedValues.add(explicitValue);
        explicitValues[fieldName] = explicitValue;
        result[fieldName] = explicitValue;
      }
    }

    // 2. Pass 2: Derive keyed HMAC-SHA256 values for un-annotated constants
    for (final field in constants) {
      final fieldName = elementNameCompat(field) ?? field.displayName;
      if (explicitValues.containsKey(fieldName)) continue;

      int value = _computeKeyedHash(
        publicName,
        fieldName,
        keyOverride: keyOverride,
        seedOverride: seedOverride,
      );
      int probe = 0;
      while (usedValues.contains(value)) {
        probe++;
        final hmac = Hmac(sha256, utf8.encode('stealth_probe:$probe'));
        final digest =
            hmac.convert(utf8.encode('$publicName::$fieldName::$value'));
        final b = digest.bytes;
        final raw = ((b[0] & 0xFF) << 24) |
            ((b[1] & 0xFF) << 16) |
            ((b[2] & 0xFF) << 8) |
            (b[3] & 0xFF);
        value = _toPositive32(raw);
      }

      usedValues.add(value);
      result[fieldName] = value;
    }

    return result;
  }

  // ---------------------------------------------------------------------------
  // Code emission
  // ---------------------------------------------------------------------------

  void _writeExtensionType(
    StringBuffer buf, {
    required String publicName,
    required List<String> fieldNames,
    required Map<String, int> valueMap,
    required bool generateWhen,
    required bool generateLabel,
    required bool generateIndex,
    required bool generateName,
    required bool obfuscateNames,
    required bool generateDebugName,
    required EnhancedEnumMembers enhanced,
    String? keyOverride,
    int? seedOverride,
    bool emitFingerprint = true,
  }) {
    if (emitFingerprint && keyOverride != null && keyOverride.isNotEmpty) {
      final fp = Hmac(sha256, utf8.encode(keyOverride))
          .convert(utf8.encode('stealth_enum:fingerprint:v1'))
          .toString()
          .substring(0, 8);
      buf.writeln('// Key fingerprint: $fp');
    }
    buf.writeln('extension type const $publicName._(int rawValue) {');

    // Static constants
    for (final name in fieldNames) {
      final hex = _formatHex(valueMap[name]!);
      buf.writeln('  static const $publicName $name = $publicName._($hex);');
    }

    buf.writeln();
    buf.writeln(
        '  /// Creates a [$publicName] instance from [rawValue] at runtime.');
    buf.writeln(
        '  const factory $publicName.fromRawValue(int rawValue) = $publicName._;');
    buf.writeln();
    buf.writeln(
        '  /// Safely parses [rawValue] into a [$publicName], returning `null` if unknown.');
    buf.writeln('  ///');
    buf.writeln(
        '  /// Use this when parsing untrusted external inputs (API responses, JSON,');
    buf.writeln('  /// databases) to prevent runtime exceptions.');
    buf.writeln('  static $publicName? tryFromRawValue(int rawValue) {');
    buf.writeln('    return switch (rawValue) {');
    for (final name in fieldNames) {
      final hex = _formatHex(valueMap[name]!);
      buf.writeln('      $hex => $name,');
    }
    buf.writeln('      _ => null,');
    buf.writeln('    };');
    buf.writeln('  }');
    buf.writeln();
    buf.writeln(
        '  /// Returns `true` if this instance represents a valid, recognized constant.');
    buf.writeln('  bool get isValid => tryFromRawValue(rawValue) != null;');
    buf.writeln();
    buf.writeln(
        '  /// Serializes this [$publicName] to its integer [rawValue].');
    buf.writeln('  ///');
    buf.writeln(
        '  /// Integer serialization leaks zero string identifiers into compiled AOT binaries.');
    buf.writeln('  int toJson() => rawValue;');
    buf.writeln();
    buf.writeln(
        '  /// Static serializer compatible with `@JsonKey(toJson: $publicName.toJsonValue)`.');
    buf.writeln(
        '  static int toJsonValue($publicName value) => value.rawValue;');
    buf.writeln();
    buf.writeln(
        '  /// Deserializes an integer [rawValue] into a [$publicName], returning `null` on unknown value.');
    buf.writeln(
        '  static $publicName? fromJson(int rawValue) => tryFromRawValue(rawValue);');
    buf.writeln();

    // Constant values list
    buf.writeln('  /// All recognized constants of [$publicName].');
    buf.writeln('  static const List<$publicName> values = [');
    for (final name in fieldNames) {
      buf.writeln('    $name,');
    }
    buf.writeln('  ];');

    // Standard enum .index (tree-shaken by AOT unless called)
    if (generateIndex) {
      _writeIndexGetter(buf, publicName, fieldNames, valueMap);
    }

    // Debug-only readable name (stripped by compiler asserts in release AOT)
    if (generateDebugName) {
      _writeDebugNameGetter(buf, publicName, fieldNames, valueMap);
    }

    // XOR helpers if needed by generateName (obfuscated) or enhanced string fields
    final needXorDecode =
        (generateName && obfuscateNames) || enhanced.usesXorDecoder;
    final needXorMatch = generateName && obfuscateNames;
    if (needXorDecode || needXorMatch) {
      buf.writeln();
      if (needXorDecode) {
        StealthXorObfuscator.writeDecodeHelper(buf);
      }
      if (needXorMatch) {
        if (needXorDecode) buf.writeln();
        StealthXorObfuscator.writeMatchHelper(buf);
      }
    }

    // Standard .name + _$matchesName (when generateName: true)
    if (generateName) {
      _writeNameHelpers(
        buf,
        publicName: publicName,
        fieldNames: fieldNames,
        valueMap: valueMap,
        obfuscateNames: obfuscateNames,
        keyOverride: keyOverride,
        seedOverride: seedOverride,
      );
    }

    // Enhanced enum members (static fields, instance fields, getters, methods)
    _writeEnhancedMembers(
      buf,
      fieldNames: fieldNames,
      valueMap: valueMap,
      enhanced: enhanced,
    );

    // Legacy label helpers (if enabled)
    if (generateLabel) {
      _writeLabelHelpers(buf, publicName, fieldNames);
    }

    // Exhaustive pattern matching helpers (if enabled)
    if (generateWhen) {
      _writeWhenHelpers(buf, publicName, fieldNames, valueMap);
    }

    buf.writeln('}');

    // Standard EnumByName ergonomics (byName, tryByName, asNameMap) on Iterable<T>
    if (generateName) {
      _writeValuesExtension(buf, publicName);
    }
  }

  void _writeIndexGetter(
    StringBuffer buf,
    String publicName,
    List<String> fieldNames,
    Map<String, int> valueMap,
  ) {
    buf.writeln();
    buf.writeln(
        '  /// Zero-based declaration index of this [$publicName] constant.');
    buf.writeln('  ///');
    buf.writeln(
        '  /// Completely tree-shaken from compiled AOT binaries unless called.');
    buf.writeln("  @pragma('vm:prefer-inline')");
    buf.writeln('  int get index => switch (rawValue) {');
    for (var i = 0; i < fieldNames.length; i++) {
      final hex = _formatHex(valueMap[fieldNames[i]]!);
      buf.writeln('        $hex => $i,');
    }
    buf.writeln("        _ => throw StateError(''),");
    buf.writeln('      };');
  }

  void _writeDebugNameGetter(
    StringBuffer buf,
    String publicName,
    List<String> fieldNames,
    Map<String, int> valueMap,
  ) {
    buf.writeln();
    buf.writeln(
        '  /// Human-readable variant name in debug/test builds; hex string in release.');
    buf.writeln('  ///');
    buf.writeln(
        '  /// Wrapped in `assert()` so Dart AOT strips all variant strings from release binaries.');
    buf.writeln('  String get debugName {');
    buf.writeln("    var resolved = '';");
    buf.writeln('    assert(() {');
    buf.writeln('      resolved = switch (rawValue) {');
    for (final name in fieldNames) {
      final hex = _formatHex(valueMap[name]!);
      buf.writeln("        $hex => '$name',");
    }
    buf.writeln("        _ => 'unknown',");
    buf.writeln('      };');
    buf.writeln('      return true;');
    buf.writeln('    }());');
    buf.writeln('    if (resolved.isNotEmpty) return resolved;');
    buf.writeln(
        "    return '0x\${rawValue.toRadixString(16).toUpperCase().padLeft(8, '0')}';");
    buf.writeln('  }');
  }

  void _writeNameHelpers(
    StringBuffer buf, {
    required String publicName,
    required List<String> fieldNames,
    required Map<String, int> valueMap,
    required bool obfuscateNames,
    String? keyOverride,
    int? seedOverride,
  }) {
    buf.writeln();
    if (obfuscateNames) {
      final encodedByField = <String, XorEncodedString>{};
      for (final name in fieldNames) {
        encodedByField[name] = StealthXorObfuscator.encode(
          name,
          'name::$publicName::$name',
          keyOverride: keyOverride,
          seedOverride: seedOverride,
        );
      }

      buf.writeln(
          '  /// Returns the constant name (equivalent to `enum.name`) via keyed XOR decoding.');
      buf.writeln('  ///');
      buf.writeln(
          '  /// Zero plain-text enum names are emitted into the binary Object Pool.');
      buf.writeln('  String get name => switch (rawValue) {');
      for (final name in fieldNames) {
        final hex = _formatHex(valueMap[name]!);
        buf.writeln(
            '        $hex => ${encodedByField[name]!.toDartExpression()},');
      }
      buf.writeln("        _ => throw StateError(''),");
      buf.writeln('      };');
      buf.writeln();
      buf.writeln('  bool _\$matchesName(String input) => switch (rawValue) {');
      for (final name in fieldNames) {
        final hex = _formatHex(valueMap[name]!);
        final enc = encodedByField[name]!;
        buf.writeln(
            '        $hex => _\$xorMatch(input, ${enc.toConstByteList()}, ${enc.toMaskHex()}),');
      }
      buf.writeln('        _ => false,');
      buf.writeln('      };');
    } else {
      buf.writeln(
          '  /// Returns the constant name as a plain-text string (equivalent to `enum.name`).');
      buf.writeln('  String get name => switch (rawValue) {');
      for (final name in fieldNames) {
        final hex = _formatHex(valueMap[name]!);
        buf.writeln("        $hex => '$name',");
      }
      buf.writeln("        _ => throw StateError(''),");
      buf.writeln('      };');
      buf.writeln();
      buf.writeln('  bool _\$matchesName(String input) => switch (rawValue) {');
      for (final name in fieldNames) {
        final hex = _formatHex(valueMap[name]!);
        buf.writeln("        $hex => input == '$name',");
      }
      buf.writeln('        _ => false,');
      buf.writeln('      };');
    }
  }

  void _writeValuesExtension(StringBuffer buf, String publicName) {
    buf.writeln();
    buf.writeln(
        '/// Standard Dart `EnumByName` ergonomics for [$publicName.values].');
    buf.writeln(
        'extension ${publicName}ValuesExtension on Iterable<$publicName> {');
    buf.writeln(
        '  /// Finds the [$publicName] matching [name], or `null` if not found.');
    buf.writeln('  $publicName? tryByName(String name) {');
    buf.writeln('    for (final value in this) {');
    buf.writeln('      if (value._\$matchesName(name)) return value;');
    buf.writeln('    }');
    buf.writeln('    return null;');
    buf.writeln('  }');
    buf.writeln();
    buf.writeln(
        '  /// Finds the [$publicName] matching [name], throwing [ArgumentError] if absent.');
    buf.writeln('  $publicName byName(String name) =>');
    buf.writeln('      tryByName(name) ?? (throw ArgumentError.value(name));');
    buf.writeln();
    buf.writeln(
        '  /// Maps each constant name in this iterable to its [$publicName] value.');
    buf.writeln('  Map<String, $publicName> asNameMap() =>');
    buf.writeln(
        '      <String, $publicName>{for (final value in this) value.name: value};');
    buf.writeln('}');
  }

  void _writeEnhancedMembers(
    StringBuffer buf, {
    required List<String> fieldNames,
    required Map<String, int> valueMap,
    required EnhancedEnumMembers enhanced,
  }) {
    for (final staticField in enhanced.staticFieldSources) {
      buf.writeln();
      buf.writeln(staticField);
    }

    for (final field in enhanced.instanceFields) {
      buf.writeln();
      for (final doc in field.docCommentLines) {
        buf.writeln('  $doc');
      }
      buf.writeln("  @pragma('vm:prefer-inline')");
      buf.writeln(
          '  ${field.typeSource} get ${field.name} => switch (rawValue) {');
      for (final constName in fieldNames) {
        final hex = _formatHex(valueMap[constName]!);
        final expr = field.valueExprByConstant[constName]!;
        buf.writeln('        $hex => $expr,');
      }
      buf.writeln("        _ => throw StateError(''),");
      buf.writeln('      };');
    }

    for (final member in enhanced.memberSources) {
      buf.writeln();
      buf.writeln(member);
    }
  }

  void _writeLabelHelpers(
    StringBuffer buf,
    String publicName,
    List<String> fieldNames,
  ) {
    buf.writeln();
    buf.writeln('  // '
        '─────────────────────────────────────────────────────────────────────────');
    buf.writeln('  // Label Ergonomics (generateLabel: true)');
    buf.writeln('  //');
    buf.writeln('  // [SECURITY WARNING]');
    buf.writeln(
        '  // These helpers emit human-readable string literals into the generated file.');
    buf.writeln(
        '  // These strings WILL be retained in the compiled AOT binary (libapp.so).');
    buf.writeln('  // '
        '─────────────────────────────────────────────────────────────────────────');
    buf.writeln();
    buf.writeln(
        '  /// Returns the original enum constant name as a string (equivalent to `enum.name`).');
    buf.writeln('  ///');
    buf.writeln(
        '  /// **Note**: This emits plain-text string literals into the compiled binary.');
    buf.writeln('  String get label => switch (this) {');
    for (final name in fieldNames) {
      buf.writeln("        $name => '$name',");
    }
    buf.writeln("        _ => 'unknown',");
    buf.writeln('      };');
    buf.writeln();
    buf.writeln(
        '  /// Looks up a [$publicName] by its [label] string (equivalent to `values.byName`).');
    buf.writeln('  ///');
    buf.writeln('  /// Returns `null` if no variant matches the given label.');
    buf.writeln(
        '  static $publicName? byLabel(String label) => switch (label) {');
    for (final name in fieldNames) {
      buf.writeln("        '$name' => $name,");
    }
    buf.writeln('        _ => null,');
    buf.writeln('      };');
  }

  void _writeWhenHelpers(
    StringBuffer buf,
    String publicName,
    List<String> fieldNames,
    Map<String, int> valueMap,
  ) {
    // ── when() ───────────────────────────────────────────────────────────────
    buf.writeln();
    buf.writeln('  /// Exhaustive pattern matching across all variants.');
    buf.writeln('  ///');
    buf.writeln('  /// Marked with `@pragma(\'vm:prefer-inline\')` to inline');
    buf.writeln(
        '  /// branch dispatch directly at the call site, eliminating helper');
    buf.writeln('  /// symbols from the compiled binary symbol table.');
    buf.writeln("  @pragma('vm:prefer-inline')");
    buf.writeln('  R when<R>({');
    for (final name in fieldNames) {
      buf.writeln('    required R Function() $name,');
    }
    buf.writeln('  }) {');
    buf.writeln('    return switch (rawValue) {');
    for (final name in fieldNames) {
      final hex = _formatHex(valueMap[name]!);
      buf.writeln('      $hex => $name(),');
    }
    // Fail-closed wildcard branch: throws without leaking string identifiers
    buf.writeln("      _ => throw StateError(''),");
    buf.writeln('    };');
    buf.writeln('  }');

    // ── maybeWhen() ───────────────────────────────────────────────────────────
    buf.writeln();
    buf.writeln(
        '  /// Partial pattern matching with a required [orElse] fallback.');
    buf.writeln('  ///');
    buf.writeln('  /// Marked with `@pragma(\'vm:prefer-inline\')` to inline');
    buf.writeln(
        '  /// branch dispatch directly at the call site, eliminating helper');
    buf.writeln('  /// symbols from the compiled binary symbol table.');
    buf.writeln("  @pragma('vm:prefer-inline')");
    buf.writeln('  R maybeWhen<R>({');
    for (final name in fieldNames) {
      buf.writeln('    R Function()? $name,');
    }
    buf.writeln('    required R Function() orElse,');
    buf.writeln('  }) {');
    buf.writeln('    return switch (rawValue) {');
    for (final name in fieldNames) {
      final hex = _formatHex(valueMap[name]!);
      buf.writeln('      $hex when $name != null => $name(),');
    }
    buf.writeln('      _ => orElse(),');
    buf.writeln('    };');
    buf.writeln('  }');
  }
}
