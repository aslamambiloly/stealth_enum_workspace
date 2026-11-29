import 'dart:io';
import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:stealth_enum_generator/src/cli/stealth_cli_engine.dart';
import 'package:stealth_enum_generator/stealth_enum_generator.dart';
import 'package:test/test.dart';

Map<String, String> _withStealthEnum(Map<String, String> sources) {
  return {
    'stealth_enum|lib/stealth_enum.dart':
        File('../stealth_enum/lib/stealth_enum.dart').readAsStringSync(),
    'stealth_enum|lib/src/stealth_enum_annotation.dart':
        File('../stealth_enum/lib/src/stealth_enum_annotation.dart')
            .readAsStringSync(),
    ...sources,
  };
}

void main() {
  group('v3.0.0 Standard Enum Parity (.index, .debugName, XOR .name)', () {
    test('emits .index, .debugName, and toJsonValue by default', () async {
      await testBuilder(
        stealthEnumBuilder(BuilderOptions.empty),
        _withStealthEnum({
          'a|lib/role.dart': '''
import 'package:stealth_enum/stealth_enum.dart';
part 'role.g.dart';
@StealthEnum()
enum _Role { guest, member, admin }
''',
        }),
        outputs: {
          'a|lib/role.stealth_enum.g.part': decodedMatches(
            allOf([
              contains('int get index => switch (rawValue) {'),
              contains('String get debugName {'),
              contains('static int toJsonValue(Role value) => value.rawValue;'),
              isNot(contains('String get name =>')),
              isNot(contains('ValuesExtension')),
            ]),
          ),
        },
      );
    });

    test('generateIndex: false and generateDebugName: false omit them',
        () async {
      await testBuilder(
        stealthEnumBuilder(BuilderOptions.empty),
        _withStealthEnum({
          'a|lib/minimal.dart': '''
import 'package:stealth_enum/stealth_enum.dart';
part 'minimal.g.dart';
@StealthEnum(generateIndex: false, generateDebugName: false)
enum _Minimal { alpha, beta }
''',
        }),
        outputs: {
          'a|lib/minimal.stealth_enum.g.part': decodedMatches(
            allOf([
              isNot(contains('int get index')),
              isNot(contains('String get debugName')),
              isNot(contains("'alpha'")),
              contains('static const Minimal alpha = Minimal._('),
            ]),
          ),
        },
      );
    });

    test(
        'generateName: true with default obfuscateNames: true emits XOR .name & byName with zero plain-text name literals',
        () async {
      await testBuilder(
        stealthEnumBuilder(BuilderOptions.empty),
        _withStealthEnum({
          'a|lib/clearance.dart': '''
import 'package:stealth_enum/stealth_enum.dart';
part 'clearance.g.dart';
@StealthEnum(
  key: 'my_super_secret_32_char_key_1234',
  generateName: true,
  generateDebugName: false,
)
enum _Clearance { zqCanaryGuest, zqCanaryAdmin }
''',
        }),
        outputs: {
          'a|lib/clearance.stealth_enum.g.part': decodedMatches(
            allOf([
              contains(r'static String _$xorDecode(List<int> data, int mask)'),
              contains(
                  r'static bool _$xorMatch(String input, List<int> data, int mask)'),
              contains('String get name => switch (rawValue) {'),
              contains(
                  'extension ClearanceValuesExtension on Iterable<Clearance> {'),
              contains('Clearance? tryByName(String name) {'),
              contains('Clearance byName(String name) =>'),
              contains('Map<String, Clearance> asNameMap() =>'),
              // Plain-text canary strings MUST NOT appear in .name or byName
              isNot(contains("'zqCanaryGuest'")),
              isNot(contains("'zqCanaryAdmin'")),
            ]),
          ),
        },
      );
    });

    test('generateName: true with obfuscateNames: false emits plain-text name',
        () async {
      await testBuilder(
        stealthEnumBuilder(BuilderOptions.empty),
        _withStealthEnum({
          'a|lib/plain_name.dart': '''
import 'package:stealth_enum/stealth_enum.dart';
part 'plain_name.g.dart';
@StealthEnum(generateName: true, obfuscateNames: false)
enum _PlainName { light, dark }
''',
        }),
        outputs: {
          'a|lib/plain_name.stealth_enum.g.part': decodedMatches(
            allOf([
              contains("=> 'light',"),
              contains("=> 'dark',"),
              contains("=> input == 'light',"),
              isNot(contains(r'_$xorDecode')),
            ]),
          ),
        },
      );
    });

    test('forbid_plaintext_strings: true rejects generateLabel and plain names',
        () async {
      final logs = <String>[];
      await testBuilder(
        stealthEnumBuilder(
          const BuilderOptions({'forbid_plaintext_strings': true}),
        ),
        _withStealthEnum({
          'a|lib/bad_label.dart': '''
import 'package:stealth_enum/stealth_enum.dart';
part 'bad_label.g.dart';
@StealthEnum(generateLabel: true)
enum _BadLabel { a }
''',
          'a|lib/bad_name.dart': '''
import 'package:stealth_enum/stealth_enum.dart';
part 'bad_name.g.dart';
@StealthEnum(generateName: true, obfuscateNames: false)
enum _BadName { a }
''',
        }),
        outputs: {},
        onLog: (LogRecord r) => logs.add(r.message),
      );
      expect(logs, anyElement(contains('forbid_plaintext_strings is enabled')));
      expect(
        logs.where((m) => m.contains('forbid_plaintext_strings is enabled')),
        hasLength(2),
      );
    });

    test('reserves index, name, debugName, and toJsonValue constant names',
        () async {
      final logs = <String>[];
      await testBuilder(
        stealthEnumBuilder(BuilderOptions.empty),
        _withStealthEnum({
          'a|lib/bad_const.dart': '''
import 'package:stealth_enum/stealth_enum.dart';
part 'bad_const.g.dart';
@StealthEnum()
enum _BadConst { index, valid }
''',
        }),
        outputs: {},
        onLog: (LogRecord r) => logs.add(r.message),
      );
      expect(
        logs,
        anyElement(contains('collides with a generated extension type member')),
      );
    });
  });

  group('v3.0.0 Enhanced Enum Parity', () {
    test(
        'extracts final fields, XOR-obfuscated String fields, getters, methods, static members, and injects fail-closed switches',
        () async {
      await testBuilder(
        stealthEnumBuilder(BuilderOptions.empty),
        _withStealthEnum({
          'a|lib/plan.dart': '''
import 'package:stealth_enum/stealth_enum.dart';
part 'plan.g.dart';

@StealthEnum(key: 'enhanced_enum_secret_key_24_plus')
enum _Plan {
  free(cents: 0, paid: false, badge: 'zqSecretFreeBadge'),
  pro(cents: 999, paid: true, badge: 'zqSecretProBadge');

  const _Plan({required this.cents, required this.paid, required this.badge});

  final int cents;
  final bool paid;
  final String badge;

  static const int currencyFactor = 100;

  bool get isEnterprise => cents >= 5000;

  int yearlyCents([int discount = 20]) =>
      (cents * 12 * (100 - discount)) ~/ currencyFactor;

  String describe(_Plan other) => switch (this) {
    _Plan.free => 'free',
    _Plan.pro => other == _Plan.pro ? 'pro' : 'mixed',
  };
}
''',
        }),
        outputs: {
          'a|lib/plan.stealth_enum.g.part': decodedMatches(
            allOf([
              contains('static const int currencyFactor = 100;'),
              contains('int get cents => switch (rawValue) {'),
              contains('bool get paid => switch (rawValue) {'),
              contains('String get badge => switch (rawValue) {'),
              contains(r'_$xorDecode(const <int>['),
              isNot(contains("'zqSecretFreeBadge'")),
              isNot(contains("'zqSecretProBadge'")),
              contains('bool get isEnterprise => cents >= 5000;'),
              contains('int yearlyCents([int discount = 20]) =>'),
              contains('String describe(Plan other) => switch (this) {'),
              contains('Plan.free =>'),
              contains("_ => throw StateError('')"),
            ]),
          ),
        },
      );
    });
  });

  group('v3.0.0 CLI Engine (migrate, revert, check)', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('stealth_enum_cli_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
        'migrate converts public enum, detects .name usage, and protects switches',
        () {
      final libDir = Directory(p.join(tempDir.path, 'lib'))..createSync();
      final enumFile = File(p.join(libDir.path, 'role.dart'))
        ..writeAsStringSync('''
enum UserRole {
  guest,
  admin;

  bool get isAdmin => this == UserRole.admin;
}
''');
      final callerFile = File(p.join(libDir.path, 'usage.dart'))
        ..writeAsStringSync('''
import 'role.dart';

String formatRole(UserRole role) {
  print(role.name);
  return switch (role) {
    UserRole.guest => 'G',
    UserRole.admin => 'A',
  };
}
''');

      final res = StealthCliEngine.migrate(paths: [libDir.path]);
      expect(res.migratedEnums, equals(['UserRole']));
      expect(res.modifiedFiles, hasLength(2));

      final updatedEnum = enumFile.readAsStringSync();
      expect(
        updatedEnum,
        allOf([
          contains('// ignore_for_file: unused_element, unused_field'),
          contains("import 'package:stealth_enum/stealth_enum.dart';"),
          contains("part 'role.g.dart';"),
          contains('@StealthEnum(generateName: true)'),
          contains('enum _UserRole {'),
          contains('this == _UserRole.admin'),
        ]),
      );

      final updatedCaller = callerFile.readAsStringSync();
      expect(
        updatedCaller,
        contains("_ => throw StateError('')"),
      );
    });

    test('revert (default enhanced) preserves helpers and deletes sole .g.dart',
        () {
      final libDir = Directory(p.join(tempDir.path, 'lib'))..createSync();
      final enumFile = File(p.join(libDir.path, 'tier.dart'))
        ..writeAsStringSync('''
// ignore_for_file: unused_element, unused_field

import 'package:stealth_enum/stealth_enum.dart';

part 'tier.g.dart';

@StealthEnum()
enum _Tier {
  @StealthValue(0x10000001)
  free,
  pro,
}
''');
      final gFile = File(p.join(libDir.path, 'tier.g.dart'))
        ..writeAsStringSync('''
// GENERATED CODE - DO NOT MODIFY BY HAND
part of 'tier.dart';
// StealthEnumGenerator
extension type const Tier._(int rawValue) {
  static const Tier free = Tier._(0x10000001);
  static const Tier pro = Tier._(0x22222222);
}
''');

      final res = StealthCliEngine.revert(paths: [libDir.path]);
      expect(res.revertedEnums, equals(['Tier']));
      expect(res.deletedFiles, contains(gFile.path));
      expect(gFile.existsSync(), isFalse);

      final reverted = enumFile.readAsStringSync();
      expect(reverted, contains('enum Tier {'));
      expect(reverted, contains('int get rawValue => switch (this) {'));
      expect(reverted, contains('0x10000001'));
      expect(reverted, contains('0x22222222'));
      expect(reverted, contains('R when<R>({'));
      expect(reverted, isNot(contains('@StealthEnum')));
      expect(reverted, isNot(contains('@StealthValue')));
      expect(reverted, isNot(contains("part 'tier.g.dart';")));
      expect(
          reverted, isNot(contains('package:stealth_enum/stealth_enum.dart')));
    });

    test('revert --plain restores minimal enum and rewrites .when() to switch',
        () {
      final libDir = Directory(p.join(tempDir.path, 'lib'))..createSync();
      final enumFile = File(p.join(libDir.path, 'status.dart'))
        ..writeAsStringSync('''
import 'package:stealth_enum/stealth_enum.dart';

part 'status.g.dart';

@StealthEnum()
enum _Status { open, closed }
''');
      final usageFile = File(p.join(libDir.path, 'usage.dart'))
        ..writeAsStringSync('''
import 'status.dart';
String text(Status s) => s.when(open: () => 'Open', closed: () => 'Closed');
''');

      final res = StealthCliEngine.revert(paths: [libDir.path], plain: true);
      expect(res.revertedEnums, equals(['Status']));

      final revertedEnum = enumFile.readAsStringSync();
      expect(revertedEnum.trim(), equals('enum Status { open, closed }'));

      final revertedUsage = usageFile.readAsStringSync();
      expect(
        revertedUsage,
        contains(
            "switch (s) { Status.open => 'Open', Status.closed => 'Closed' }"),
      );
    });

    test(
        'check detects missing variant in fail-closed switch and strict strings',
        () {
      final libDir = Directory(p.join(tempDir.path, 'lib'))..createSync();
      File(p.join(libDir.path, 'auth.dart')).writeAsStringSync('''
import 'package:stealth_enum/stealth_enum.dart';
part 'auth.g.dart';

@StealthEnum(generateLabel: true)
enum _AuthRole { guest, member, admin }

String labelOf(_AuthRole dummy, dynamic role) => switch (role) {
  AuthRole.guest => 'G',
  AuthRole.member => 'M',
  _ => throw StateError(''),
};
''');

      final res = StealthCliEngine.check(
        paths: [libDir.path],
        strictStrings: true,
      );
      expect(res.enums, hasLength(1));
      expect(res.hasErrors, isTrue);
      expect(
        res.issues.map((i) => i.message),
        allOf([
          anyElement(contains('missing case(s) admin')),
          anyElement(contains('generateLabel: true')),
        ]),
      );
    });
  });
}
