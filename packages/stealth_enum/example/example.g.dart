// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'example.dart';

// **************************************************************************
// StealthEnumGenerator
// **************************************************************************

extension type const SubscriptionStatus._(int rawValue) {
  static const SubscriptionStatus trial = SubscriptionStatus._(0x6D4F8E2A);
  static const SubscriptionStatus active = SubscriptionStatus._(0x1E87A3A1);
  static const SubscriptionStatus expired = SubscriptionStatus._(0x52D63F0E);
  static const SubscriptionStatus cancelled = SubscriptionStatus._(0x2F0C94B7);

  /// Creates a [SubscriptionStatus] instance from [rawValue] at runtime.
  const factory SubscriptionStatus.fromRawValue(int rawValue) =
      SubscriptionStatus._;

  /// Safely parses [rawValue] into a [SubscriptionStatus], returning `null` if unknown.
  static SubscriptionStatus? tryFromRawValue(int rawValue) {
    return switch (rawValue) {
      0x6D4F8E2A => trial,
      0x1E87A3A1 => active,
      0x52D63F0E => expired,
      0x2F0C94B7 => cancelled,
      _ => null,
    };
  }

  /// Returns `true` if this instance represents a valid, recognized constant.
  bool get isValid => tryFromRawValue(rawValue) != null;

  /// Serializes this [SubscriptionStatus] to its integer [rawValue].
  int toJson() => rawValue;

  /// Static serializer compatible with `@JsonKey(toJson: SubscriptionStatus.toJsonValue)`.
  static int toJsonValue(SubscriptionStatus value) => value.rawValue;

  /// Deserializes an integer [rawValue] into a [SubscriptionStatus], returning `null` on unknown value.
  static SubscriptionStatus? fromJson(int rawValue) =>
      tryFromRawValue(rawValue);

  /// All recognized constants of [SubscriptionStatus].
  static const List<SubscriptionStatus> values = [
    trial,
    active,
    expired,
    cancelled,
  ];

  /// Zero-based declaration index of this [SubscriptionStatus] constant.
  @pragma('vm:prefer-inline')
  int get index => switch (rawValue) {
        0x6D4F8E2A => 0,
        0x1E87A3A1 => 1,
        0x52D63F0E => 2,
        0x2F0C94B7 => 3,
        _ => throw StateError(''),
      };

  /// Human-readable variant name in debug/test builds; hex string in release.
  String get debugName {
    var resolved = '';
    assert(() {
      resolved = switch (rawValue) {
        0x6D4F8E2A => 'trial',
        0x1E87A3A1 => 'active',
        0x52D63F0E => 'expired',
        0x2F0C94B7 => 'cancelled',
        _ => 'unknown',
      };
      return true;
    }());
    if (resolved.isNotEmpty) return resolved;
    return '0x${rawValue.toRadixString(16).toUpperCase().padLeft(8, '0')}';
  }

  @pragma('vm:prefer-inline')
  R when<R>({
    required R Function() trial,
    required R Function() active,
    required R Function() expired,
    required R Function() cancelled,
  }) {
    return switch (rawValue) {
      0x6D4F8E2A => trial(),
      0x1E87A3A1 => active(),
      0x52D63F0E => expired(),
      0x2F0C94B7 => cancelled(),
      _ => throw StateError(''),
    };
  }

  @pragma('vm:prefer-inline')
  R maybeWhen<R>({
    R Function()? trial,
    R Function()? active,
    R Function()? expired,
    R Function()? cancelled,
    required R Function() orElse,
  }) {
    return switch (rawValue) {
      0x6D4F8E2A when trial != null => trial(),
      0x1E87A3A1 when active != null => active(),
      0x52D63F0E when expired != null => expired(),
      0x2F0C94B7 when cancelled != null => cancelled(),
      _ => orElse(),
    };
  }
}
