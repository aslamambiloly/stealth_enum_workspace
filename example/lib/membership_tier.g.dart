// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'membership_tier.dart';

// **************************************************************************
// StealthEnumGenerator
// **************************************************************************

// Key fingerprint: 4156e52c
extension type const MembershipTier._(int rawValue) {
  static const MembershipTier free = MembershipTier._(0x72651D31);
  static const MembershipTier pro = MembershipTier._(0x495306D6);
  static const MembershipTier enterprise = MembershipTier._(0x7E651006);

  /// Creates a [MembershipTier] instance from [rawValue] at runtime.
  const factory MembershipTier.fromRawValue(int rawValue) = MembershipTier._;

  /// Safely parses [rawValue] into a [MembershipTier], returning `null` if unknown.
  ///
  /// Use this when parsing untrusted external inputs (API responses, JSON,
  /// databases) to prevent runtime exceptions.
  static MembershipTier? tryFromRawValue(int rawValue) {
    return switch (rawValue) {
      0x72651D31 => free,
      0x495306D6 => pro,
      0x7E651006 => enterprise,
      _ => null,
    };
  }

  /// Returns `true` if this instance represents a valid, recognized constant.
  bool get isValid => tryFromRawValue(rawValue) != null;

  /// Serializes this [MembershipTier] to its integer [rawValue].
  ///
  /// Integer serialization leaks zero string identifiers into compiled AOT binaries.
  int toJson() => rawValue;

  /// Static serializer compatible with `@JsonKey(toJson: MembershipTier.toJsonValue)`.
  static int toJsonValue(MembershipTier value) => value.rawValue;

  /// Deserializes an integer [rawValue] into a [MembershipTier], returning `null` on unknown value.
  static MembershipTier? fromJson(int rawValue) => tryFromRawValue(rawValue);

  /// All recognized constants of [MembershipTier].
  static const List<MembershipTier> values = [
    free,
    pro,
    enterprise,
  ];

  /// Zero-based declaration index of this [MembershipTier] constant.
  ///
  /// Completely tree-shaken from compiled AOT binaries unless called.
  @pragma('vm:prefer-inline')
  int get index => switch (rawValue) {
        0x72651D31 => 0,
        0x495306D6 => 1,
        0x7E651006 => 2,
        _ => throw StateError(''),
      };

  /// Human-readable variant name in debug/test builds; hex string in release.
  ///
  /// Wrapped in `assert()` so Dart AOT strips all variant strings from release binaries.
  String get debugName {
    var resolved = '';
    assert(() {
      resolved = switch (rawValue) {
        0x72651D31 => 'free',
        0x495306D6 => 'pro',
        0x7E651006 => 'enterprise',
        _ => 'unknown',
      };
      return true;
    }());
    if (resolved.isNotEmpty) return resolved;
    return '0x${rawValue.toRadixString(16).toUpperCase().padLeft(8, '0')}';
  }

  static String _$xorDecode(List<int> data, int mask) {
    final codes = List<int>.filled(data.length, 0);
    for (var i = 0; i < data.length; i++) {
      codes[i] = data[i] ^ ((mask + i * 0x45D9) & 0xFFFF);
    }
    return String.fromCharCodes(codes);
  }

  static bool _$xorMatch(String input, List<int> data, int mask) {
    if (input.length != data.length) return false;
    for (var i = 0; i < data.length; i++) {
      if (input.codeUnitAt(i) != (data[i] ^ ((mask + i * 0x45D9) & 0xFFFF))) {
        return false;
      }
    }
    return true;
  }

  /// Returns the constant name (equivalent to `enum.name`) via keyed XOR decoding.
  ///
  /// Zero plain-text enum names are emitted into the binary Object Pool.
  String get name => switch (rawValue) {
        0x72651D31 =>
          _$xorDecode(const <int>[0x81A0, 0xC7ED, 0x0D1D, 0x5334], 0x81C6),
        0x495306D6 => _$xorDecode(const <int>[0x49E7, 0x8F02, 0xD526], 0x4997),
        0x7E651006 => _$xorDecode(const <int>[
            0xAC16,
            0xF222,
            0x3851,
            0x7D9B,
            0xC3A5,
            0x09C0,
            0x4FFB,
            0x950B,
            0xDB48,
            0x2171
          ], 0xAC73),
        _ => throw StateError(''),
      };

  bool _$matchesName(String input) => switch (rawValue) {
        0x72651D31 => _$xorMatch(
            input, const <int>[0x81A0, 0xC7ED, 0x0D1D, 0x5334], 0x81C6),
        0x495306D6 =>
          _$xorMatch(input, const <int>[0x49E7, 0x8F02, 0xD526], 0x4997),
        0x7E651006 => _$xorMatch(
            input,
            const <int>[
              0xAC16,
              0xF222,
              0x3851,
              0x7D9B,
              0xC3A5,
              0x09C0,
              0x4FFB,
              0x950B,
              0xDB48,
              0x2171
            ],
            0xAC73),
        _ => false,
      };

  static const int annualMonths = 12;

  @pragma('vm:prefer-inline')
  int get priceCents => switch (rawValue) {
        0x72651D31 => 0,
        0x495306D6 => 999,
        0x7E651006 => 4999,
        _ => throw StateError(''),
      };

  @pragma('vm:prefer-inline')
  bool get isPaid => switch (rawValue) {
        0x72651D31 => false,
        0x495306D6 => true,
        0x7E651006 => true,
        _ => throw StateError(''),
      };

  @pragma('vm:prefer-inline')
  String get badgeCode => switch (rawValue) {
        0x72651D31 => _$xorDecode(const <int>[
            0x7ACB,
            0xC0FB,
            0x0620,
            0x4C5D,
            0x927B,
            0xD78F,
            0x1DB5,
            0x63D9,
            0xA93B,
            0xEF33,
            0x354F,
            0x7B63,
            0xC0B8,
            0x06F0,
            0x4CFD,
            0x920D,
            0xD824
          ], 0x7AB1),
        0x495306D6 => _$xorDecode(const <int>[
            0x29DB,
            0x6F0B,
            0xB510,
            0xFB4D,
            0x416B,
            0x86BF,
            0xCCC5,
            0x12E9,
            0x582B,
            0x9E23,
            0xE47F,
            0x2993,
            0x6FA8,
            0xB5F6,
            0xFB0D,
            0x4137
          ], 0x29A1),
        0x7E651006 => _$xorDecode(const <int>[
            0x4788,
            0x8DBA,
            0xD3E7,
            0x191C,
            0x5F38,
            0xA54E,
            0xEB7A,
            0x3098,
            0x76F8,
            0xBCF2,
            0x0208,
            0x4822,
            0x8E7B,
            0xD3B2,
            0x19BE,
            0x5FDD,
            0xA5E7,
            0xEB29,
            0x3144,
            0x777F,
            0xBC8F,
            0x02CC,
            0x48FD
          ], 0x47F2),
        _ => throw StateError(''),
      };

  bool get isEnterprise => this == MembershipTier.enterprise;

  int annualCents([int discountPercent = 20]) =>
      (priceCents * annualMonths * (100 - discountPercent)) ~/ 100;

  String tierHeadline() => switch (this) {
        MembershipTier.free => 'Starter',
        MembershipTier.pro => 'Professional',
        MembershipTier.enterprise => 'Enterprise',
        _ => throw StateError('')
      };

  /// Exhaustive pattern matching across all variants.
  ///
  /// Marked with `@pragma('vm:prefer-inline')` to inline
  /// branch dispatch directly at the call site, eliminating helper
  /// symbols from the compiled binary symbol table.
  @pragma('vm:prefer-inline')
  R when<R>({
    required R Function() free,
    required R Function() pro,
    required R Function() enterprise,
  }) {
    return switch (rawValue) {
      0x72651D31 => free(),
      0x495306D6 => pro(),
      0x7E651006 => enterprise(),
      _ => throw StateError(''),
    };
  }

  /// Partial pattern matching with a required [orElse] fallback.
  ///
  /// Marked with `@pragma('vm:prefer-inline')` to inline
  /// branch dispatch directly at the call site, eliminating helper
  /// symbols from the compiled binary symbol table.
  @pragma('vm:prefer-inline')
  R maybeWhen<R>({
    R Function()? free,
    R Function()? pro,
    R Function()? enterprise,
    required R Function() orElse,
  }) {
    return switch (rawValue) {
      0x72651D31 when free != null => free(),
      0x495306D6 when pro != null => pro(),
      0x7E651006 when enterprise != null => enterprise(),
      _ => orElse(),
    };
  }
}

/// Standard Dart `EnumByName` ergonomics for [MembershipTier.values].
extension MembershipTierValuesExtension on Iterable<MembershipTier> {
  /// Finds the [MembershipTier] matching [name], or `null` if not found.
  MembershipTier? tryByName(String name) {
    for (final value in this) {
      if (value._$matchesName(name)) return value;
    }
    return null;
  }

  /// Finds the [MembershipTier] matching [name], throwing [ArgumentError] if absent.
  MembershipTier byName(String name) =>
      tryByName(name) ?? (throw ArgumentError.value(name));

  /// Maps each constant name in this iterable to its [MembershipTier] value.
  Map<String, MembershipTier> asNameMap() =>
      <String, MembershipTier>{for (final value in this) value.name: value};
}
