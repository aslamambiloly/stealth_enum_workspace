import 'dart:convert';
import 'dart:io';
import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:crypto/crypto.dart';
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

  group('v3.0.0 Extended Extractor & Generator Edge Coverage', () {
    test(
        'extracts doubles (nan, infinity, -0.0), List/Set/Map (const & XOR), nested enums, field docs, factory ctors, and SwitchStatement',
        () async {
      final logs = <String>[];
      await testBuilder(
        stealthEnumBuilder(BuilderOptions.empty),
        _withStealthEnum({
          'a|lib/rich.dart': '''
import 'package:stealth_enum/stealth_enum.dart';
part 'rich.g.dart';

enum AuxFlag { low, high }

@StealthEnum(key: 'rich_enhanced_enum_secret_key_32')
enum _RichNode {
  alpha(
    ratio: double.nan,
    tags: ['a', 'b'],
    intSet: {1, 2},
    strSet: {'s1'},
    intMap: {1: 10},
    strMap: {'k': 'v'},
    aux: AuxFlag.low,
    next: null,
  ),
  beta(
    ratio: double.infinity,
    tags: [],
    intSet: {},
    strSet: {'s2'},
    intMap: {},
    strMap: {'k2': 'v2'},
    aux: AuxFlag.high,
    next: _RichNode.alpha,
  ),
  gamma(
    ratio: double.negativeInfinity,
    tags: ['c'],
    intSet: {3},
    strSet: {},
    intMap: {2: 20},
    strMap: {},
    aux: AuxFlag.low,
    next: null,
  ),
  delta(
    ratio: -0.0,
    tags: [],
    intSet: {},
    strSet: {},
    intMap: {},
    strMap: {},
    aux: AuxFlag.high,
    next: null,
  );

  const _RichNode({
    required this.ratio,
    required this.tags,
    required this.intSet,
    required this.strSet,
    required this.intMap,
    required this.strMap,
    required this.aux,
    required this.next,
  });

  /// Ratio documentation line.
  final double ratio;
  final List<String> tags;
  final Set<int> intSet;
  final Set<String> strSet;
  final Map<int, int> intMap;
  final Map<String, String> strMap;
  final AuxFlag aux;
  final _RichNode? next;

  factory _RichNode.fromTag(String tag) =>
      tag == 'a' ? _RichNode.alpha : _RichNode.beta;

  int classify(_RichNode other) {
    switch (other) {
      case _RichNode.alpha:
        return 1;
      case _RichNode.beta:
        return 2;
    }
  }

  @override
  String toString() => 'ignored';
}
''',
        }),
        outputs: {
          'a|lib/rich.stealth_enum.g.part': decodedMatches(
            allOf([
              contains('/// Ratio documentation line.'),
              contains('double get ratio => switch (rawValue) {'),
              contains('double.nan'),
              contains('double.infinity'),
              contains('double.negativeInfinity'),
              contains('-0.0'),
              contains('const {1, 2}'),
              contains('const {1: 10}'),
              contains('AuxFlag.low'),
              contains('RichNode.alpha'),
              contains('RichNode? get next => switch (rawValue) {'),
              contains("factory RichNode.fromTag(String tag) =>"),
              contains('int classify(RichNode other) {'),
              contains('default:'),
              contains("throw StateError('');"),
              isNot(contains('String toString()')),
            ]),
          ),
        },
        onLog: (LogRecord r) => logs.add(r.message),
      );
      expect(
        logs,
        anyElement(contains('cannot be declared on a Dart extension type')),
      );
    });

    test(
        'obfuscateStringFields: false escapes strings and forbid_plaintext_strings rejects them',
        () async {
      await testBuilder(
        stealthEnumBuilder(BuilderOptions.empty),
        _withStealthEnum({
          'a|lib/plain_fields.dart': r'''
import 'package:stealth_enum/stealth_enum.dart';
part 'plain_fields.g.dart';

@StealthEnum(
  key: 'plain_fields_secret_key_24_chars_x',
  obfuscateStringFields: false,
)
enum _PlainFields {
  a("line1\nline2\r\t\$x'\\\x01");

  const _PlainFields(this.text);
  final String text;
}
''',
        }),
        outputs: {
          'a|lib/plain_fields.stealth_enum.g.part': decodedMatches(
            contains(r"'line1\nline2\r\t\$x\'\\\x01'"),
          ),
        },
      );

      final logs = <String>[];
      await testBuilder(
        stealthEnumBuilder(
          const BuilderOptions({'forbid_plaintext_strings': true}),
        ),
        _withStealthEnum({
          'a|lib/forbidden_plain_field.dart': '''
import 'package:stealth_enum/stealth_enum.dart';
part 'forbidden_plain_field.g.dart';

@StealthEnum(
  key: 'forbidden_plain_field_secret_24c',
  obfuscateStringFields: false,
)
enum _ForbiddenPlainField {
  a('secret');
  const _ForbiddenPlainField(this.text);
  final String text;
}
''',
        }),
        outputs: {},
        onLog: (LogRecord r) => logs.add(r.message),
      );
      expect(
        logs,
        anyElement(
          contains('obfuscateStringFields: false on String fields'),
        ),
      );
    });

    test(
        'rejects colliding static field, instance field, method, factory, and unsupported field type',
        () async {
      for (final source in [
        '''
@StealthEnum()
enum _CollidingStatic {
  a;
  static const int toJsonValue = 1;
}
''',
        '''
@StealthEnum()
enum _CollidingField {
  a(1);
  const _CollidingField(this.rawValue);
  final int rawValue;
}
''',
        '''
@StealthEnum()
enum _CollidingMethod {
  a;
  int toJson() => 1;
}
''',
        '''
@StealthEnum()
enum _CollidingFactory {
  a;
  factory _CollidingFactory.fromJson(int v) => _CollidingFactory.a;
}
''',
        '''
class CustomObj { const CustomObj(); }
@StealthEnum()
enum _UnsupportedField {
  a(CustomObj());
  const _UnsupportedField(this.obj);
  final CustomObj obj;
}
''',
      ]) {
        final logs = <String>[];
        await testBuilder(
          stealthEnumBuilder(BuilderOptions.empty),
          _withStealthEnum({
            'a|lib/bad_member.dart':
                "import 'package:stealth_enum/stealth_enum.dart';\npart 'bad_member.g.dart';\n$source",
          }),
          outputs: {},
          onLog: (LogRecord r) => logs.add(r.message),
        );
        expect(logs, isNotEmpty,
            reason: 'Expected validation error for $source');
      }
    });

    test('hash collision probe resolves unique values deterministically',
        () async {
      const key = 'collision_probe_secret_key_24_chars';
      final digest = Hmac(sha256, utf8.encode(key))
          .convert(utf8.encode('CollisionTest::second'))
          .bytes;
      final raw = ((digest[0] & 0xFF) << 24) |
          ((digest[1] & 0xFF) << 16) |
          ((digest[2] & 0xFF) << 8) |
          (digest[3] & 0xFF);
      final pos = raw & 0x7FFFFFFF;
      final collidingHex = pos < 0x10000000 ? pos + 0x10000000 : pos;
      final hexStr =
          '0x${collidingHex.toRadixString(16).toUpperCase().padLeft(8, '0')}';

      await testBuilder(
        stealthEnumBuilder(BuilderOptions.empty),
        _withStealthEnum({
          'a|lib/collision.dart': '''
import 'package:stealth_enum/stealth_enum.dart';
part 'collision.g.dart';

@StealthEnum(key: '$key')
enum _CollisionTest {
  @StealthValue($hexStr)
  first,
  second,
}
''',
        }),
        outputs: {
          'a|lib/collision.stealth_enum.g.part': decodedMatches(
            allOf([
              contains(
                  'static const CollisionTest first = CollisionTest._($hexStr);'),
              isNot(contains(
                  'static const CollisionTest second = CollisionTest._($hexStr);')),
            ]),
          ),
        },
      );
    });

    test(
        'CLI migrate handles AddressType firstWhere lambda, --enums, --key, --use-when, library/import/part, and file paths',
        () {
      final tempDir =
          Directory.systemTemp.createTempSync('stealth_enum_cli_ext_');
      try {
        final libDir = Directory(p.join(tempDir.path, 'lib'))..createSync();
        final addrFile = File(p.join(libDir.path, 'address.dart'))
          ..writeAsStringSync('''
library address_lib;

import 'dart:core';

/// Address type doc.
enum AddressType { home, office }

enum IgnoredEnum { x, y }
''');
        final modelFile = File(p.join(libDir.path, 'model.dart'))
          ..writeAsStringSync('''
import 'address.dart';

AddressType parseType(Map<String, dynamic> json) {
  final defaultVal = AddressType.home;
  print(defaultVal.name);
  for (final t in AddressType.values) {
    print(t.name);
  }
  return AddressType.values.firstWhere(
    (e) => e.name == json['type'],
    orElse: () => AddressType.home,
  );
}

String describe(AddressType t) => switch (t) {
  AddressType.home => 'Home',
  AddressType.office => 'Office',
};

void act(AddressType t) {
  switch (t) {
    case AddressType.home:
      print(1);
    case AddressType.office:
      print(2);
  }
}

int grouped(AddressType t) => switch (t) {
  AddressType.home || AddressType.office => 1,
};
''');

        final res = StealthCliEngine.migrate(
          paths: [addrFile.path, modelFile.path],
          targetEnums: {'AddressType'},
          secretKey: 'cli_test_secret_key_24_chars_min',
          useWhen: true,
        );
        expect(res.migratedEnums, equals(['AddressType']));
        final addrSrc = addrFile.readAsStringSync();
        expect(
            addrSrc,
            contains(
                "@StealthEnum(key: 'cli_test_secret_key_24_chars_min', generateName: true)"));
        expect(addrSrc,
            contains("import 'package:stealth_enum/stealth_enum.dart';"));
        expect(addrSrc, contains("part 'address.g.dart';"));
        expect(addrSrc, contains('enum _AddressType { home, office }'));
        expect(addrSrc, contains('enum IgnoredEnum { x, y }'));

        final modelSrc = modelFile.readAsStringSync();
        expect(modelSrc,
            contains("t.when(home: () => 'Home', office: () => 'Office')"));
        expect(modelSrc, contains("default:\n      throw StateError('');"));
        expect(modelSrc, contains("_ => throw StateError('')"));

        // Running migrate again yields no eligible enums
        final emptyRes = StealthCliEngine.migrate(
          paths: [libDir.path],
          targetEnums: {'AddressType'},
        );
        expect(emptyRes.migratedEnums, isEmpty);
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
        'CLI revert handles shared .g.dart, --enums, --plain return blocks, and empty runs',
        () {
      final tempDir =
          Directory.systemTemp.createTempSync('stealth_enum_revert_ext_');
      try {
        final libDir = Directory(p.join(tempDir.path, 'lib'))..createSync();
        final sharedFile = File(p.join(libDir.path, 'shared.dart'))
          ..writeAsStringSync('''
import 'package:stealth_enum/stealth_enum.dart';

part 'shared.g.dart';

@StealthEnum(key: 'revert_test_secret_key_24_chars_1')
enum _Mode {
  @StealthValue(0x10000001)
  fast,
  slow,
}

@StealthEnum()
enum _Kept { a, b }

String runMode(_Mode dummy, dynamic m) => m.when(
  fast: () {
    return 'F';
  },
  slow: () => 'S',
);
''');
        File(p.join(libDir.path, 'shared.g.dart')).writeAsStringSync('''
part of 'shared.dart';
// StealthEnumGenerator
// JsonSerializableGenerator
''');

        final res = StealthCliEngine.revert(
          paths: [libDir.path],
          targetEnums: {'Mode'},
          plain: true,
        );
        expect(res.revertedEnums, equals(['Mode']));
        expect(res.deletedFiles, isEmpty);
        expect(sharedFile.readAsStringSync(), contains('enum Mode {'));
        expect(sharedFile.readAsStringSync(), contains('enum _Kept { a, b }'));
        expect(
          sharedFile.readAsStringSync(),
          contains("switch (m) { Mode.fast => 'F', Mode.slow => 'S' }"),
        );

        // Now revert _Kept (without deleting shared.g.dart due to JsonSerializableGenerator)
        final res2 = StealthCliEngine.revert(paths: [libDir.path]);
        expect(res2.revertedEnums, equals(['Kept']));
        expect(res2.notes, anyElement(contains('JsonSerializableGenerator')));

        // Running revert again finds nothing
        final emptyRevert = StealthCliEngine.revert(paths: [libDir.path]);
        expect(emptyRevert.revertedEnums, isEmpty);
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
        'CLI check reports all diagnostics (non-private, strict strings, requireKey, missing switch cases/catch-alls)',
        () {
      final tempDir =
          Directory.systemTemp.createTempSync('stealth_enum_check_ext_');
      try {
        final libDir = Directory(p.join(tempDir.path, 'lib'))..createSync();
        File(p.join(libDir.path, 'issues.dart')).writeAsStringSync('''
import 'package:stealth_enum/stealth_enum.dart';

@StealthEnum(generateName: true, obfuscateNames: false, obfuscateStringFields: false)
enum PublicBad { one, two, three }

int f1(PublicBad x) => switch (x) {
  PublicBad.one || PublicBad.two => 1,
};

void f2(PublicBad x) {
  switch (x) {
    case PublicBad.one:
      break;
    default:
      throw StateError('');
  }
}

void f3(PublicBad x) {
  switch (x) {
    case PublicBad.one:
      break;
  }
}
''');

        final res = StealthCliEngine.check(
          paths: [libDir.path],
          strictStrings: true,
          requireKey: true,
          requireExhaustiveAll: true,
        );
        expect(res.hasErrors, isTrue);
        final msgs = res.issues.map((i) => i.toString()).toList();
        expect(msgs, anyElement(contains('must be private')));
        expect(msgs, anyElement(contains('obfuscateNames: false')));
        expect(msgs, anyElement(contains('disables obfuscateStringFields')));
        expect(msgs, anyElement(contains('has no enum-level key')));
        expect(msgs, anyElement(contains('missing case(s) three')));
        expect(msgs, anyElement(contains('missing case(s) two, three')));
        expect(msgs, anyElement(contains('no fail-closed wildcard branch')));
        expect(msgs, anyElement(contains('no fail-closed default branch')));
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
