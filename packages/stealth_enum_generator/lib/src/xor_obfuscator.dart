import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Encoded XOR payload ready for emitting into generated Dart code.
class XorEncodedString {
  /// XOR-encoded UTF-16 code units.
  final List<int> encodedUnits;

  /// Deterministic 16-bit mask used as the initial keystream state.
  final int mask;

  /// Creates an [XorEncodedString].
  const XorEncodedString(this.encodedUnits, this.mask);

  /// Returns a valid Dart expression that decodes this string at runtime
  /// using the generated `_$xorDecode` helper without plain-text string literals.
  String toDartExpression() {
    if (encodedUnits.isEmpty) {
      return "''";
    }
    final hexList = encodedUnits
        .map((u) => '0x${u.toRadixString(16).toUpperCase().padLeft(4, '0')}')
        .join(', ');
    final maskHex = '0x${mask.toRadixString(16).toUpperCase().padLeft(4, '0')}';
    return '_\$xorDecode(const <int>[$hexList], $maskHex)';
  }

  /// Returns a valid Dart `const <int>[...]` literal of the encoded units.
  String toConstByteList() {
    final hexList = encodedUnits
        .map((u) => '0x${u.toRadixString(16).toUpperCase().padLeft(4, '0')}')
        .join(', ');
    return 'const <int>[$hexList]';
  }

  /// Returns the formatted 16-bit hex mask literal.
  String toMaskHex() =>
      '0x${mask.toRadixString(16).toUpperCase().padLeft(4, '0')}';
}

/// Deterministic HMAC-SHA256 keyed XOR string obfuscator.
///
/// Converts plain-text identifiers and enhanced-enum string fields into
/// integer arrays so compiled AOT binaries contain zero plain-text UTF-8/UTF-16
/// string literals in the Dart VM Object Pool (`pp.txt`).
class StealthXorObfuscator {
  StealthXorObfuscator._();

  static const int _stepMultiplier = 0x45D9;

  /// Derives key bytes matching [StealthEnumGenerator]'s precedence rules.
  static List<int> resolveKeyBytes({
    String? keyOverride,
    int? seedOverride,
  }) {
    if (keyOverride != null && keyOverride.isNotEmpty) {
      return utf8.encode(keyOverride);
    }
    if (seedOverride != null) {
      return utf8.encode('stealth_enum:seed:$seedOverride');
    }
    return utf8.encode('stealth_enum:default_salt:0xDEADBEEF');
  }

  /// Encodes [value] with a deterministic 16-bit mask derived from HMAC-SHA256
  /// over [domainSalt].
  static XorEncodedString encode(
    String value,
    String domainSalt, {
    String? keyOverride,
    int? seedOverride,
  }) {
    final keyBytes = resolveKeyBytes(
      keyOverride: keyOverride,
      seedOverride: seedOverride,
    );
    final digest = Hmac(sha256, keyBytes)
        .convert(utf8.encode('stealth_enum:xor_v1:$domainSalt'))
        .bytes;
    final mask = ((digest[0] & 0xFF) << 8) | (digest[1] & 0xFF);
    final units = value.codeUnits;
    final encoded = List<int>.generate(
      units.length,
      (i) => units[i] ^ ((mask + i * _stepMultiplier) & 0xFFFF),
    );
    return XorEncodedString(encoded, mask);
  }

  /// Writes the runtime `_$xorDecode` helper method into [buf].
  static void writeDecodeHelper(StringBuffer buf) {
    buf.writeln('  static String _\$xorDecode(List<int> data, int mask) {');
    buf.writeln('    final codes = List<int>.filled(data.length, 0);');
    buf.writeln('    for (var i = 0; i < data.length; i++) {');
    buf.writeln('      codes[i] = data[i] ^ ((mask + i * 0x45D9) & 0xFFFF);');
    buf.writeln('    }');
    buf.writeln('    return String.fromCharCodes(codes);');
    buf.writeln('  }');
  }

  /// Writes the runtime `_$xorMatch` zero-allocation string matching helper.
  static void writeMatchHelper(StringBuffer buf) {
    buf.writeln(
        '  static bool _\$xorMatch(String input, List<int> data, int mask) {');
    buf.writeln('    if (input.length != data.length) return false;');
    buf.writeln('    for (var i = 0; i < data.length; i++) {');
    buf.writeln(
        '      if (input.codeUnitAt(i) != (data[i] ^ ((mask + i * 0x45D9) & 0xFFFF))) {');
    buf.writeln('        return false;');
    buf.writeln('      }');
    buf.writeln('    }');
    buf.writeln('    return true;');
    buf.writeln('  }');
  }
}
