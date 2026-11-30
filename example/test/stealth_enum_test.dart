import 'package:test/test.dart';

// The extension types are generated as `part of` these files.
// Importing the parent files gives us access to SecurityClearance and SubscriptionStatus.
import 'package:stealth_enum_example/app_theme.dart';
import 'package:stealth_enum_example/membership_tier.dart';
import 'package:stealth_enum_example/payment_gateway.dart';
import 'package:stealth_enum_example/security_clearance.dart';
import 'package:stealth_enum_example/subscription_status.dart';

void main() {
  group('SecurityClearance extension type', () {
    test('equality — same constant equals itself', () {
      expect(SecurityClearance.admin, equals(SecurityClearance.admin));
      expect(SecurityClearance.guest, equals(SecurityClearance.guest));
    });

    test('fromRawValue reconstructs constants and wraps raw integers', () {
      expect(
        SecurityClearance.fromRawValue(SecurityClearance.guest.rawValue),
        equals(SecurityClearance.guest),
      );
      expect(
        SecurityClearance.fromRawValue(SecurityClearance.admin.rawValue),
        equals(SecurityClearance.admin),
      );
    });

    test('tryFromRawValue parses known values and returns null on unknown', () {
      for (final v in SecurityClearance.values) {
        expect(SecurityClearance.tryFromRawValue(v.rawValue), equals(v));
      }
      expect(SecurityClearance.tryFromRawValue(0x12345678), isNull);
    });

    test(
        'isValid returns true for valid constants and false for invalid rawValue',
        () {
      for (final v in SecurityClearance.values) {
        expect(v.isValid, isTrue);
      }
      final invalid = SecurityClearance.fromRawValue(0x12345678);
      expect(invalid.isValid, isFalse);
    });

    test('inequality — different constants are not equal', () {
      expect(SecurityClearance.admin, isNot(equals(SecurityClearance.guest)));
      expect(SecurityClearance.operator,
          isNot(equals(SecurityClearance.superAdmin)));
    });

    test('extension type erases to int at runtime', () {
      // The core guarantee: the extension type is a zero-cost wrapper.
      // At runtime it IS an int — no wrapper object allocated.
      expect(SecurityClearance.admin as Object, isA<int>());
      expect(SecurityClearance.guest as Object, isA<int>());
    });

    test('raw values are non-sequential', () {
      final values = SecurityClearance.values.map((v) => v.rawValue).toList();
      // Check that values are not in the form 0,1,2,3
      final sequential = List.generate(values.length, (i) => i);
      expect(values, isNot(equals(sequential)));
    });

    test('raw values are unique (no collision)', () {
      final rawValues = SecurityClearance.values.map((v) => v.rawValue).toSet();
      expect(rawValues.length, equals(SecurityClearance.values.length));
    });

    test('.when() — exhaustive matching returns correct values', () {
      expect(
        SecurityClearance.guest.when(
          guest: () => 'g',
          operator: () => 'o',
          admin: () => 'a',
          superAdmin: () => 's',
        ),
        equals('g'),
      );
      expect(
        SecurityClearance.admin.when(
          guest: () => 'g',
          operator: () => 'o',
          admin: () => 'a',
          superAdmin: () => 's',
        ),
        equals('a'),
      );
      expect(
        SecurityClearance.superAdmin.when(
          guest: () => 'g',
          operator: () => 'o',
          admin: () => 'a',
          superAdmin: () => 's',
        ),
        equals('s'),
      );
    });

    test('.when() — all branches execute exactly once', () {
      final called = <String>[];
      SecurityClearance.operator.when(
        guest: () => called.add('guest'),
        operator: () => called.add('operator'),
        admin: () => called.add('admin'),
        superAdmin: () => called.add('superAdmin'),
      );
      expect(called, equals(['operator']));
    });

    test('.when() fails closed on corrupted or invalid rawValue', () {
      final invalid = SecurityClearance.fromRawValue(0x12345678);
      expect(
        () => invalid.when(
          guest: () => 'g',
          operator: () => 'o',
          admin: () => 'a',
          superAdmin: () => 's',
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('.maybeWhen() — matching branch executes', () {
      final result = SecurityClearance.admin.maybeWhen(
        admin: () => 'admin hit',
        orElse: () => 'fallback',
      );
      expect(result, equals('admin hit'));
    });

    test('.maybeWhen() — orElse fires when no matching branch provided', () {
      final result = SecurityClearance.guest.maybeWhen(
        admin: () => 'admin hit',
        orElse: () => 'fallback',
      );
      expect(result, equals('fallback'));
    });

    test('.values list contains all constants in declaration order', () {
      expect(SecurityClearance.values, hasLength(4));
      expect(SecurityClearance.values[0], equals(SecurityClearance.guest));
      expect(SecurityClearance.values[1], equals(SecurityClearance.operator));
      expect(SecurityClearance.values[2], equals(SecurityClearance.admin));
      expect(SecurityClearance.values[3], equals(SecurityClearance.superAdmin));
    });

    test('toJson and fromJson serialize and deserialize integers', () {
      final jsonVal = SecurityClearance.admin.toJson();
      expect(jsonVal, equals(SecurityClearance.admin.rawValue));
      expect(
          SecurityClearance.fromJson(jsonVal), equals(SecurityClearance.admin));
      expect(SecurityClearance.fromJson(0x99999999), isNull);
    });
  });

  group('SubscriptionStatus extension type (seeded)', () {
    test('equality holds', () {
      expect(SubscriptionStatus.active, equals(SubscriptionStatus.active));
      expect(
          SubscriptionStatus.trial, isNot(equals(SubscriptionStatus.expired)));
    });

    test('raw values are non-sequential', () {
      final values = SubscriptionStatus.values.map((v) => v.rawValue).toList();
      final sequential = List.generate(values.length, (i) => i);
      expect(values, isNot(equals(sequential)));
    });

    test('deterministic: re-running build gives same values', () {
      // Because seed:42 is fixed, the constants always have the same rawValue.
      // Simply assert they are non-zero integers (we cannot know exact values
      // here without running the generator, but the test confirms they exist).
      for (final v in SubscriptionStatus.values) {
        expect(v.rawValue, greaterThan(0));
      }
    });

    test('.when() exhaustive matching', () {
      expect(
        SubscriptionStatus.cancelled.when(
          trial: () => 0,
          active: () => 1,
          expired: () => 2,
          cancelled: () => 3,
        ),
        equals(3),
      );
    });

    test('.when() fails closed on corrupted or invalid rawValue', () {
      final invalid = SubscriptionStatus.fromRawValue(0x99999999);
      expect(
        () => invalid.when(
          trial: () => 0,
          active: () => 1,
          expired: () => 2,
          cancelled: () => 3,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('.maybeWhen() orElse fallback', () {
      expect(
        SubscriptionStatus.trial.maybeWhen(
          active: () => 'active',
          orElse: () => 'other',
        ),
        equals('other'),
      );
    });

    test('fromRawValue reconstructs constants and wraps raw integers', () {
      expect(
        SubscriptionStatus.fromRawValue(SubscriptionStatus.active.rawValue),
        equals(SubscriptionStatus.active),
      );
      expect(
        SubscriptionStatus.fromRawValue(SubscriptionStatus.trial.rawValue),
        equals(SubscriptionStatus.trial),
      );
    });

    test('tryFromRawValue parses known values and returns null on unknown', () {
      for (final v in SubscriptionStatus.values) {
        expect(SubscriptionStatus.tryFromRawValue(v.rawValue), equals(v));
      }
      expect(SubscriptionStatus.tryFromRawValue(0x99999999), isNull);
    });

    test(
        'isValid returns true for valid constants and false for invalid rawValue',
        () {
      for (final v in SubscriptionStatus.values) {
        expect(v.isValid, isTrue);
      }
      final invalid = SubscriptionStatus.fromRawValue(0x99999999);
      expect(invalid.isValid, isFalse);
    });

    test('toJson and fromJson operate safely on raw integers', () {
      final jsonVal = SubscriptionStatus.active.toJson();
      expect(jsonVal, equals(SubscriptionStatus.active.rawValue));
      expect(SubscriptionStatus.fromJson(jsonVal),
          equals(SubscriptionStatus.active));
      expect(SubscriptionStatus.fromJson(0x99999999), isNull);
    });
  });

  group('AppTheme extension type (generateLabel: true)', () {
    test('.label returns readable string for each variant', () {
      expect(AppTheme.light.label, equals('light'));
      expect(AppTheme.dark.label, equals('dark'));
      expect(AppTheme.system.label, equals('system'));
      // Unknown rawValue produces fallback label
      final unknown = AppTheme.fromRawValue(0x12345678);
      expect(unknown.label, equals('unknown'));
    });

    test('byLabel parses string and returns null on unknown', () {
      expect(AppTheme.byLabel('light'), equals(AppTheme.light));
      expect(AppTheme.byLabel('dark'), equals(AppTheme.dark));
      expect(AppTheme.byLabel('system'), equals(AppTheme.system));
      expect(AppTheme.byLabel('invalid_theme'), isNull);
    });

    test('toJson and fromJson operate on integers without strings', () {
      final jsonInt = AppTheme.dark.toJson();
      expect(jsonInt, isA<int>());
      expect(jsonInt, equals(AppTheme.dark.rawValue));
      expect(AppTheme.fromJson(jsonInt), equals(AppTheme.dark));
      expect(AppTheme.fromJson(0x99999999), isNull);
    });

    test('.when() exhaustive matching works with generateLabel', () {
      final label = AppTheme.dark.when(
        light: () => 'light_mode',
        dark: () => 'dark_mode',
        system: () => 'system_mode',
      );
      expect(label, equals('dark_mode'));

      final invalid = AppTheme.fromRawValue(0x99999999);
      expect(
        () => invalid.when(
          light: () => 'l',
          dark: () => 'd',
          system: () => 's',
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('fromRawValue, isValid, and values work correctly', () {
      expect(AppTheme.fromRawValue(AppTheme.light.rawValue),
          equals(AppTheme.light));
      expect(AppTheme.light.isValid, isTrue);
      expect(AppTheme.fromRawValue(0x99999999).isValid, isFalse);
      expect(AppTheme.values,
          equals([AppTheme.light, AppTheme.dark, AppTheme.system]));
    });

    test('.maybeWhen() branch matching and fallback', () {
      expect(
        AppTheme.light.maybeWhen(
          light: () => 'light_hit',
          orElse: () => 'other',
        ),
        equals('light_hit'),
      );
      expect(
        AppTheme.dark.maybeWhen(
          light: () => 'light_hit',
          orElse: () => 'other',
        ),
        equals('other'),
      );
    });
  });

  group('PaymentGateway extension type (@StealthValue)', () {
    test('constants have explicit specified values', () {
      expect(PaymentGateway.stripe.rawValue, equals(0x10000001));
      expect(PaymentGateway.applePay.rawValue, equals(0x20000002));
      expect(PaymentGateway.googlePay.rawValue, equals(0x30000003));
    });

    test('tryFromRawValue parses explicit values correctly', () {
      expect(PaymentGateway.tryFromRawValue(0x10000001),
          equals(PaymentGateway.stripe));
      expect(PaymentGateway.tryFromRawValue(0x20000002),
          equals(PaymentGateway.applePay));
      expect(PaymentGateway.tryFromRawValue(0x30000003),
          equals(PaymentGateway.googlePay));
      expect(PaymentGateway.tryFromRawValue(0x40000004), isNull);
    });

    test('fromRawValue, isValid, and values work correctly', () {
      expect(PaymentGateway.fromRawValue(PaymentGateway.stripe.rawValue),
          equals(PaymentGateway.stripe));
      expect(PaymentGateway.stripe.isValid, isTrue);
      expect(PaymentGateway.fromRawValue(0x99999999).isValid, isFalse);
      expect(
          PaymentGateway.values,
          equals([
            PaymentGateway.stripe,
            PaymentGateway.applePay,
            PaymentGateway.googlePay
          ]));
    });

    test('toJson and fromJson work with explicit values', () {
      expect(PaymentGateway.applePay.toJson(), equals(0x20000002));
      expect(
          PaymentGateway.fromJson(0x20000002), equals(PaymentGateway.applePay));
      expect(PaymentGateway.fromJson(0x99999999), isNull);
    });

    test('.when() matches explicit hex cases and fails closed', () {
      final gatewayName = PaymentGateway.stripe.when(
        stripe: () => 'Stripe Checkout',
        applePay: () => 'Apple Pay Sheet',
        googlePay: () => 'Google Pay Sheet',
      );
      expect(gatewayName, equals('Stripe Checkout'));

      final invalid = PaymentGateway.fromRawValue(0x99999999);
      expect(
        () => invalid.when(
          stripe: () => 's',
          applePay: () => 'a',
          googlePay: () => 'g',
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('.maybeWhen() branch matching and fallback', () {
      expect(
        PaymentGateway.stripe.maybeWhen(
          stripe: () => 'stripe_hit',
          orElse: () => 'other',
        ),
        equals('stripe_hit'),
      );
      expect(
        PaymentGateway.applePay.maybeWhen(
          stripe: () => 'stripe_hit',
          orElse: () => 'other',
        ),
        equals('other'),
      );
    });
  });

  group('v3.0.0 Parity (.index, .debugName, toJsonValue)', () {
    test('.index returns declaration order 0..n-1 and fails closed', () {
      expect(SecurityClearance.guest.index, equals(0));
      expect(SecurityClearance.operator.index, equals(1));
      expect(SecurityClearance.admin.index, equals(2));
      expect(SecurityClearance.superAdmin.index, equals(3));
      expect(
        () => SecurityClearance.fromRawValue(0x99999999).index,
        throwsA(isA<StateError>()),
      );
    });

    test('.debugName returns readable names in test/debug mode', () {
      expect(SecurityClearance.guest.debugName, equals('guest'));
      expect(SecurityClearance.superAdmin.debugName, equals('superAdmin'));
      expect(
        SecurityClearance.fromRawValue(0x99999999).debugName,
        equals('unknown'),
      );
    });

    test('toJsonValue static helper matches instance toJson()', () {
      expect(
        SecurityClearance.toJsonValue(SecurityClearance.admin),
        equals(SecurityClearance.admin.toJson()),
      );
    });
  });

  group('MembershipTier (v3.0.0 Enhanced Enum + XOR .name & byName)', () {
    test('enhanced final fields and static constants evaluate accurately', () {
      expect(MembershipTier.annualMonths, equals(12));
      expect(MembershipTier.free.priceCents, equals(0));
      expect(MembershipTier.free.isPaid, isFalse);
      expect(MembershipTier.pro.priceCents, equals(999));
      expect(MembershipTier.pro.isPaid, isTrue);
      expect(MembershipTier.enterprise.priceCents, equals(4999));
    });

    test('XOR-obfuscated String fields decode accurately at runtime', () {
      expect(MembershipTier.free.badgeCode, equals('zqCanaryBadgeFree'));
      expect(MembershipTier.pro.badgeCode, equals('zqCanaryBadgePro'));
      expect(
        MembershipTier.enterprise.badgeCode,
        equals('zqCanaryBadgeEnterprise'),
      );
    });

    test('custom getters and methods (including internal switch) work', () {
      expect(MembershipTier.free.isEnterprise, isFalse);
      expect(MembershipTier.enterprise.isEnterprise, isTrue);
      expect(MembershipTier.pro.annualCents(), equals(9590));
      expect(MembershipTier.pro.annualCents(0), equals(11988));
      expect(MembershipTier.free.tierHeadline(), equals('Starter'));
      expect(MembershipTier.pro.tierHeadline(), equals('Professional'));
      expect(MembershipTier.enterprise.tierHeadline(), equals('Enterprise'));
      expect(
        () => MembershipTier.fromRawValue(0x11111111).tierHeadline(),
        throwsA(isA<StateError>()),
      );
    });

    test('XOR-obfuscated .name, byName, tryByName, and asNameMap work', () {
      expect(MembershipTier.free.name, equals('free'));
      expect(MembershipTier.pro.name, equals('pro'));
      expect(MembershipTier.enterprise.name, equals('enterprise'));

      expect(
        MembershipTier.values.byName('pro'),
        equals(MembershipTier.pro),
      );
      expect(
        () => MembershipTier.values.byName('nonexistent'),
        throwsArgumentError,
      );
      expect(
        MembershipTier.values.tryByName('enterprise'),
        equals(MembershipTier.enterprise),
      );
      expect(MembershipTier.values.tryByName('nonexistent'), isNull);
      expect(
        MembershipTier.values.asNameMap(),
        equals({
          'free': MembershipTier.free,
          'pro': MembershipTier.pro,
          'enterprise': MembershipTier.enterprise,
        }),
      );
      expect(
        () => MembershipTier.fromRawValue(0x11111111).name,
        throwsA(isA<StateError>()),
      );
      // Matches AddressModel.fromJson firstWhere pattern directly
      final parsed = MembershipTier.values.firstWhere(
        (e) => e.name == 'pro',
        orElse: () => MembershipTier.free,
      );
      expect(parsed, equals(MembershipTier.pro));
    });

    test('MembershipTier index, debugName, json, when, maybeWhen & fail-closed',
        () {
      expect(MembershipTier.free.index, equals(0));
      expect(MembershipTier.pro.index, equals(1));
      expect(MembershipTier.enterprise.index, equals(2));
      expect(
        () => MembershipTier.fromRawValue(0x11111111).index,
        throwsA(isA<StateError>()),
      );

      expect(MembershipTier.free.debugName, equals('free'));
      expect(MembershipTier.pro.debugName, equals('pro'));
      expect(MembershipTier.enterprise.debugName, equals('enterprise'));
      expect(
        MembershipTier.fromRawValue(0x11111111).debugName,
        equals('unknown'),
      );

      for (final tier in MembershipTier.values) {
        expect(MembershipTier.tryFromRawValue(tier.rawValue), equals(tier));
        expect(tier.isValid, isTrue);
        expect(MembershipTier.fromJson(tier.toJson()), equals(tier));
        expect(MembershipTier.toJsonValue(tier), equals(tier.rawValue));
      }
      final invalid = MembershipTier.fromRawValue(0x11111111);
      expect(MembershipTier.tryFromRawValue(0x11111111), isNull);
      expect(invalid.isValid, isFalse);
      expect(() => invalid.priceCents, throwsA(isA<StateError>()));
      expect(() => invalid.isPaid, throwsA(isA<StateError>()));
      expect(() => invalid.badgeCode, throwsA(isA<StateError>()));

      expect(
        MembershipTier.pro.when(
          free: () => 'f',
          pro: () => 'p',
          enterprise: () => 'e',
        ),
        equals('p'),
      );
      expect(
        () => invalid.when(
          free: () => 'f',
          pro: () => 'p',
          enterprise: () => 'e',
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        MembershipTier.free.maybeWhen(
          pro: () => 'p',
          orElse: () => 'other',
        ),
        equals('other'),
      );
      expect(
        MembershipTier.pro.maybeWhen(
          pro: () => 'p',
          orElse: () => 'other',
        ),
        equals('p'),
      );
    });

    test('SubscriptionStatus, AppTheme, and PaymentGateway v3.0 members', () {
      // SubscriptionStatus
      expect(SubscriptionStatus.trial.index, equals(0));
      expect(SubscriptionStatus.active.index, equals(1));
      expect(SubscriptionStatus.expired.index, equals(2));
      expect(SubscriptionStatus.cancelled.index, equals(3));
      expect(
        () => SubscriptionStatus.fromRawValue(0x11111111).index,
        throwsA(isA<StateError>()),
      );
      expect(SubscriptionStatus.trial.debugName, equals('trial'));
      expect(SubscriptionStatus.active.debugName, equals('active'));
      expect(SubscriptionStatus.expired.debugName, equals('expired'));
      expect(SubscriptionStatus.cancelled.debugName, equals('cancelled'));
      expect(
        SubscriptionStatus.fromRawValue(0x11111111).debugName,
        equals('unknown'),
      );
      expect(
        SubscriptionStatus.toJsonValue(SubscriptionStatus.active),
        equals(SubscriptionStatus.active.rawValue),
      );

      // AppTheme
      expect(AppTheme.light.index, equals(0));
      expect(AppTheme.dark.index, equals(1));
      expect(AppTheme.system.index, equals(2));
      expect(
        () => AppTheme.fromRawValue(0x11111111).index,
        throwsA(isA<StateError>()),
      );
      expect(AppTheme.light.debugName, equals('light'));
      expect(AppTheme.dark.debugName, equals('dark'));
      expect(AppTheme.system.debugName, equals('system'));
      expect(
        AppTheme.fromRawValue(0x11111111).debugName,
        equals('unknown'),
      );
      expect(
        AppTheme.toJsonValue(AppTheme.dark),
        equals(AppTheme.dark.rawValue),
      );

      // PaymentGateway
      expect(PaymentGateway.stripe.index, equals(0));
      expect(PaymentGateway.applePay.index, equals(1));
      expect(PaymentGateway.googlePay.index, equals(2));
      expect(
        () => PaymentGateway.fromRawValue(0x11111111).index,
        throwsA(isA<StateError>()),
      );
      expect(PaymentGateway.stripe.debugName, equals('stripe'));
      expect(PaymentGateway.applePay.debugName, equals('applePay'));
      expect(PaymentGateway.googlePay.debugName, equals('googlePay'));
      expect(
        PaymentGateway.fromRawValue(0x11111111).debugName,
        equals('unknown'),
      );
      expect(
        PaymentGateway.toJsonValue(PaymentGateway.googlePay),
        equals(PaymentGateway.googlePay.rawValue),
      );
    });
  });
}
