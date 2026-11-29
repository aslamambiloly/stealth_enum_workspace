import 'package:stealth_enum/stealth_enum.dart';

part 'membership_tier.g.dart';

/// Enhanced enum example demonstrating v3.0.0 capabilities:
/// - `final` fields (`priceCents`, `isPaid`, XOR-obfuscated `badgeCode`)
/// - Custom getters and methods (including an internal exhaustive `switch`)
/// - `generateName: true` with default `obfuscateNames: true` (XOR `.name` & `values.byName()`)
@StealthEnum(
  key: 'example_membership_tier_secret_32b',
  generateName: true,
)
enum _MembershipTier {
  free(priceCents: 0, isPaid: false, badgeCode: 'zqCanaryBadgeFree'),
  pro(priceCents: 999, isPaid: true, badgeCode: 'zqCanaryBadgePro'),
  enterprise(
      priceCents: 4999, isPaid: true, badgeCode: 'zqCanaryBadgeEnterprise');

  const _MembershipTier({
    required this.priceCents,
    required this.isPaid,
    required this.badgeCode,
  });

  final int priceCents;
  final bool isPaid;
  final String badgeCode;

  static const int annualMonths = 12;

  bool get isEnterprise => this == _MembershipTier.enterprise;

  int annualCents([int discountPercent = 20]) =>
      (priceCents * annualMonths * (100 - discountPercent)) ~/ 100;

  String tierHeadline() => switch (this) {
        _MembershipTier.free => 'Starter',
        _MembershipTier.pro => 'Professional',
        _MembershipTier.enterprise => 'Enterprise',
      };
}
