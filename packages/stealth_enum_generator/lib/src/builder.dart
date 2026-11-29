import 'dart:io';
import 'package:build/build.dart';
import 'package:source_gen/source_gen.dart';
import 'package:stealth_enum_generator/src/stealth_enum_generator.dart';

/// Entry point called by `build_runner` via `build.yaml`.
///
/// Uses [SharedPartBuilder] so the generated `*.g.dart` file is shared with
/// other part-based generators (json_serializable, freezed, riverpod, etc.).
Builder stealthEnumBuilder(BuilderOptions options) {
  final rawKey = options.config['key']?.toString() ??
      Platform.environment['STEALTH_ENUM_KEY'];
  final trimmedKey = rawKey?.trim();
  final defaultKey =
      (trimmedKey != null && trimmedKey.isNotEmpty) ? trimmedKey : null;

  final requireKey = _parseBool(
    options.config['require_key'],
    Platform.environment['STEALTH_ENUM_REQUIRE_KEY'],
  );

  final forbidPlaintextStrings = _parseBool(
    options.config['forbid_plaintext_strings'],
    Platform.environment['STEALTH_ENUM_FORBID_PLAINTEXT'],
  );

  return SharedPartBuilder(
    [
      StealthEnumGenerator(
        defaultKey: defaultKey,
        requireKey: requireKey,
        forbidPlaintextStrings: forbidPlaintextStrings,
      ),
    ],
    'stealth_enum',
  );
}

bool _parseBool(dynamic configVal, String? envVal) {
  return configVal == true ||
      configVal == 'true' ||
      envVal == '1' ||
      envVal == 'true';
}
