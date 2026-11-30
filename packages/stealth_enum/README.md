
<p align="center">
  <a href="https://pub.dev/packages/stealth_enum"><img src="https://img.shields.io/pub/v/stealth_enum.svg" alt="pub version"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT"></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/Dart-3.3%2B-blue?logo=dart" alt="Dart"></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.19%2B-blue?logo=flutter" alt="Flutter"></a>
  <br>
  <a href="https://codecov.io/gh/aslamambiloly/stealth_enum_workspace"><img src="https://codecov.io/gh/aslamambiloly/stealth_enum_workspace/graph/badge.svg" alt="codecov"></a>
</p>

<p align="center">
  <a href="https://ko-fi.com/N7K021PF59"><img src="https://raw.githubusercontent.com/aslamambiloly/curved_navigation_bar_pro/main/doc/coffee.png" alt="Support me on Ko-fi" width="400"></a>
</p>

A zero-overhead Dart & Flutter defense-in-depth code generator that eliminates enum string anchors and sequential jump tables from compiled AOT binaries while preserving **enhanced-enum & standard Dart enum ergonomics**.

## The `Issue` : (
You maybe already doing:

✅ `--obfuscate --split-debug-info=.`<br>
✅ SSL Certificate Pinning.<br>
✅ App Attest & App Integrity.<br>
✅ [freeRasp](https://pub.dev/packages/freerasp).<br>
✅ [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage).<br>
✅ [envied](https://pub.dev/packages/envied).<br>

Do you feel like you are protected? Yes, but there's a small catch when it comes to reverse engineering.

❌ **Dart enums still expose their names intentionally in compiled AOT binaries**.

## The `Solution` : )
When you compile a Flutter app with `--obfuscate --split-debug-info`, Dart strips class and function symbols. But **enum identifier strings are intentionally preserved** in the Dart Object Pool (`pp.txt` in Blutter) just to support `.name` and `.toString()`.

AI assisted reverse engineering pipelines like **REA (Reverse Engineer Anything)**, **Blutter**, and **Ghidra** use these plain text strings as anchors. They locate the string in decompiled assembly, trace cross-references back to your obfuscated business logic, and reconstruct your licensing, authentication, and security checks.

Standard enums also compile to sequential indices (`0, 1, 2, 3`), creating predictable jump tables that decompilers immediately identify.

```text
// What Blutter sees in pp.txt (Standard Enum):
"SubscriptionStatus"  "trial"  "active"  "expired"  "cancelled"

// What Ghidra sees in ARM64 (With stealth_enum):
CMP W0, #0x4B91E20A   // Is it a math constant? Hash? Memory offset?
CMP W0, #0x7C104F8B
CMP W0, #0x1D55A9C3
```

## What to change in the `code`?
Not much! Just make your enum private and add `@StealthEnum()` (or run `dart run stealth_enum_generator:migrate` to automate it across existing enums):

<p>
  <img src="https://raw.githubusercontent.com/aslamambiloly/stealth_enum_workspace/main/doc/difference-rounded.png" width="550" alt="Code difference"/>
</p>

Done — your enum string tables and sequential jump tables are stripped from the AOT binary, removing one easy anchor for static analysis.

Now run:

```bash
dart run build_runner build --delete-conflicting-outputs
# or for Flutter:
flutter pub run build_runner build --delete-conflicting-outputs
```

And enjoy using the **same enum name**, **enhanced enum fields & methods**, **`.index`**, **`.debugName`**, and **optional XOR-obfuscated `.name` / `values.byName()`** as if nothing changed:

<p>
  <img src="https://raw.githubusercontent.com/aslamambiloly/stealth_enum_workspace/main/doc/before-after.png" width="550" alt="Before and After"/>
</p>

## Threat Model: What It Raises the Cost Of vs. What It Doesn't

`stealth_enum` is a **narrow, defense-in-depth static hardening layer** — intended for apps with sensitive client-side logic that already apply baseline protections (`--obfuscate --split-debug-info`, certificate pinning, integrity checks).

| Scope | What `stealth_enum` DOES | What `stealth_enum` DOES NOT do |
|---|---|---|
| **Static Object Pool (`pp.txt`)** | Erases private source enum names and avoids plain-text literals (using XOR byte arrays if `generateName: true`). | Does **not** hide other string literals in your app (API URLs, JSON keys, error messages, platform channel names, UI copy). |
| **Constants & Jump Tables** | Replaces `0, 1, 2` indices with independent 32-bit hex values; with a secret `key:`, prevents offline hash-to-name dictionary reversal. | Does **not** hide surrounding control flow — an analyst reading `CMP W0, #0x18C38206` can still infer what the branch does from its destination. |
| **Runtime & Tampering** | Fails closed (`StateError('')`) on unknown raw ints in `.when()` without leaking variant strings. | Does **not** stop **Frida hooking or binary patching**. Client-side gates for roles, paywalls, or entitlements are always bypassable on a compromised device — **enforce authorization server-side**. |
| **XOR `.name` & `String` fields** | Keeps strings out of `strings` / Blutter `pp.txt` static scans. | Is **obfuscation, not encryption** — both the XOR data and decoder ship in the binary and can be recovered via dynamic hooking or disassembly. |

**Practical trade-offs to weigh before adopting:**
- Native Dart `switch` loses compiler exhaustiveness on extension types (`int` representation) and requires `_ => throw StateError('')`; use `.when()` or run `dart run stealth_enum_generator:check` in CI.
- Requires `build_runner` for annotated enums (use **Selective Stealth** below — keep plain UI enums untouched).
- Release `.debugName` logs show hex (`0x18C38206`) rather than names.
- Reordering/adding/removing constants does **not** change existing `rawValue`s, but rotating `key:` or renaming constants does — freeze persisted DB/API values with `@StealthValue`.

> [!TIP]
> **Best Practice — Selective Stealth & Zero Lock-In:**
> You do **not** need to obfuscate harmless UI enums (`ButtonSize`, `TabOrder`, `SortDirection`). Apply `@StealthEnum()` only to **security-sensitive enums** (paywalls, subscription tiers, admin/permission gates, feature flags, anti-tamper states).
> Prefer prototyping with normal Dart enums first? Write standard enums during early prototyping, convert selectively in one command with `dart run stealth_enum_generator:migrate`, and cleanly undo anytime with `dart run stealth_enum_generator:revert`.

## Table of Contents

- [Threat Model: What It Raises the Cost Of vs. What It Doesn't](#threat-model-what-it-raises-the-cost-of-vs-what-it-doesnt)

- [Compatibility](#compatibility)
- [Features](#features)
- [Getting started](#getting-started)
- [Usage](#usage)
  - [1. Annotate a private enum](#1-annotate-a-private-enum)
  - [2. Run the code generator](#2-run-the-code-generator)
  - [3. Use the generated extension type](#3-use-the-generated-extension-type)
  - [Enhanced Enums (fields, constructors, getters & methods)](#enhanced-enums-fields-constructors-getters--methods)
  - [Standard Enum Parity: `.index`, `.debugName`, XOR `.name` & `byName()`](#standard-enum-parity-index-debugname-xor-name--byname)
  - [Native Dart `switch` + Static Exhaustiveness (`check` CLI)](#native-dart-switch--static-exhaustiveness-check-cli)
  - [Secret key for cryptographic secrecy](#secret-key-for-cryptographic-secrecy)
  - [Custom type name](#custom-type-name)
  - [Safe Parsing & Zero-Crash Architecture](#safe-parsing--zero-crash-architecture)
  - [Zero-Overhead JSON Serialization (`toJson` / `toJsonValue` / `fromJson`)](#zero-overhead-json-serialization-tojson--tojsonvalue--fromjson)
  - [Explicit Values for Databases & APIs (`@StealthValue`)](#explicit-values-for-databases--apis-stealthvalue)
- [One-Command Migration & Revert CLI (Zero Lock-In)](#one-command-migration--revert-cli-zero-lock-in)
- [Migration Guide (Standard Enum & v2.x → v3.0.0)](#migration-guide-standard-enum--v2x--v300)
  - [Upgrading from 2.x to 3.0.0](#upgrading-from-2x-to-300)
  - [Step-by-step migration from standard enum](#step-by-step-migration-from-standard-enum)
  - [Pattern matching](#pattern-matching)
  - [Serialization / JSON](#serialization--json)
  - [Logging & debugging](#logging--debugging)
  - [Persistence & Stability Model](#persistence--stability-model)
  - [Common patterns side-by-side](#common-patterns-side-by-side)
- [Generated Output](#generated-output)
- [Empirical AOT Verification Benchmark](#empirical-aot-verification-benchmark)
- [API Reference](#api-reference)
  - [`@StealthEnum`](#stealthenum)
  - [`@StealthValue`](#stealthvalue)
  - [Generated Extension Type](#generated-extension-type)
- [Under the Hood](#under-the-hood)
- [Running the example](#running-the-example)
- [Contributing](#contributing)
- [License](#license)

## Compatibility

> `stealth_enum` is implemented entirely in **pure Dart**. So don't worry about:
> - **iOS Swift Package Manager (SPM)**: 100% compatible. Requires no CocoaPods or native SPM configuration.
> - **Android Gradle Plugin (AGP 9.0+)**: 100% immune to Kotlin Gradle Plugin (KGP) deprecations and breaking changes.

## Features

- **Zero Binary String Footprint**: Completely removes enum and constant names from compiled AOT binaries.
- **Full Enhanced-Enum Parity (v3.0+)**: Supports `final` fields, `const` constructors, custom getters, methods, operators, static members, and factory constructors — including automatic XOR obfuscation of `String` fields.
- **Standard Enum API Names (v3.0+)**:
  - `.index` (`0, 1, 2...` in declaration order, completely tree-shaken unless called).
  - `.debugName` (`assert()`-guarded so debug/test builds print `'admin'` while release AOT strips all strings and prints `'0x...'`).
  - Optional `.name`, `values.byName()`, `values.tryByName()`, and `values.asNameMap()` backed by **HMAC-keyed XOR byte arrays** (`obfuscateNames: true`) so `strings` and Blutter `pp.txt` see zero plain-text identifiers.
- **Non-Sequential Entropy**: Replaces predictable sequential indices with high-entropy 32-bit hex values derived via HMAC-SHA256.
- **Zero Runtime Overhead**: Built on Dart 3.3+ `extension type const` over primitive `int` with zero heap allocation and zero boxing.
- **Inlined Pattern Matching & Native `switch` Support**: Use `.when()` / `.maybeWhen()` (`@pragma('vm:prefer-inline')`) or native Dart `switch` verified statically with `dart run stealth_enum_generator:check`.
- **One-Command `migrate` & `revert` CLIs**: Zero vendor lock-in — convert existing enums in seconds and revert cleanly back to standalone Dart enums anytime.
- **Pure Dart**: Zero native code, zero CocoaPods or Gradle headaches.
- **AOT Verification Script**: Included shell script proves string removal empirically on your own machine.

<div align="center">

| Feature | Standard Dart `enum` | `@StealthEnum` (v3.0.0) |
|:---:|:---:|:---:|
| **Strings in Binary** | Plain-text in Object Pool (`pp.txt`) | **Zero** strings in binary (even with XOR `.name` & XOR `String` fields) |
| **Index Pattern** | Sequential `0, 1, 2, 3` (jump tables) | Non-sequential 32-bit hex (`0x4B91E20A`) + tree-shaken `.index` |
| **Enhanced Enums** | Fields, getters, methods | **Supported** (compiled to inlined switches + XOR `String` fields) |
| **Runtime Cost** | Wrapper object allocation | **Zero** (erases to raw primitive `int`) |
| **Debug Readability** | `.toString()` | `.debugName` in debug/tests (`assert`-stripped in release) |
| **Pattern Matching** | Native `switch` | Inlined `.when()` / `.maybeWhen()` OR `switch` + `check` CLI |
| **Safe Parsing** | `.values.byName()` throws | `tryFromRawValue()` / `values.tryByName()` return `null` |
| **Decompiler Visibility** | Anchors for REA & Ghidra | Indistinguishable from random constants (with secret `key:`) |
| **Tree-Shaking** | Kept in binary | **100% tree-shaken** (private source enum) |
| **Lock-In** | Native Dart | **Zero** (`dart run stealth_enum_generator:revert`) |

</div>

## Getting started

Add `stealth_enum` to your `pubspec.yaml`:

```yaml
dependencies:
  stealth_enum: ^3.0.1

dev_dependencies:
  build_runner: ^2.4.0
  stealth_enum_generator: ^3.0.1
```

Then run:

```bash
dart pub get
# or for Flutter:
flutter pub get
```

## Usage

### 1. Annotate a private enum

Define your enum as a **private** enum (prefixed with `_`) and add the `part` directive:

```dart
// lib/security_clearance.dart
import 'package:stealth_enum/stealth_enum.dart';

part 'security_clearance.g.dart';

@StealthEnum()
enum _SecurityClearance {
  guest,
  operator,
  admin,
  superAdmin,
}
```

### 2. Run the code generator

Generate the obfuscated extension types using `build_runner`:

```bash
dart run build_runner build --delete-conflicting-outputs
# or for Flutter:
flutter pub run build_runner build --delete-conflicting-outputs
```

### 3. Use the generated extension type

The generated `SecurityClearance` extension type provides compile-time type safety with zero runtime cost:

```dart
import 'security_clearance.dart';

void authorize(SecurityClearance clearance) {
  // Exhaustive pattern matching (fully inlined at compile-time):
  final role = clearance.when(
    guest: () => 'Guest Access',
    operator: () => 'Operator Access',
    admin: () => 'Administrator Access',
    superAdmin: () => 'Super Admin Access',
  );
  print(role);
}

void main() {
  authorize(SecurityClearance.admin); // → "Administrator Access"

  // Partial matching with required fallback:
  final canEdit = SecurityClearance.operator.maybeWhen(
    admin: () => true,
    superAdmin: () => true,
    orElse: () => false,
  );
  print(canEdit); // → false

  // Extension types erase to int at runtime:
  assert(SecurityClearance.admin as Object is int); // true ✓

  // Standard .index (0..n-1, tree-shaken by AOT if never called):
  print(SecurityClearance.admin.index); // → 2

  // Debug-only name (returns 'admin' in debug/test, '0x18C38206' in release AOT):
  print(SecurityClearance.admin.debugName);

  // Direct equality check:
  if (clearance == SecurityClearance.superAdmin) {
    unlockAllDoors();
  }

  // Iterate over all values:
  for (final level in SecurityClearance.values) {
    print(level.rawValue); // prints hex int (e.g. 0x18C38206)
  }
}
```

### Enhanced Enums (fields, constructors, getters & methods)

`stealth_enum` v3.0.0 preserves full enhanced-enum features. Declare `final` fields, `const` constructors, custom getters, methods, static fields/methods, and even internal `switch (this)` expressions directly on your private enum:

```dart
// lib/membership_tier.dart
import 'package:stealth_enum/stealth_enum.dart';

part 'membership_tier.g.dart';

@StealthEnum(
  key: 'REPLACE_WITH_SECRET', // or configure in build.yaml / STEALTH_ENUM_KEY
  generateName: true,
)
enum _MembershipTier {
  free(priceCents: 0, isPaid: false, badgeCode: 'FREE_PLAN'),
  pro(priceCents: 999, isPaid: true, badgeCode: 'PRO_PLAN'),
  enterprise(priceCents: 4999, isPaid: true, badgeCode: 'ENT_PLAN');

  const _MembershipTier({
    required this.priceCents,
    required this.isPaid,
    required this.badgeCode,
  });

  final int priceCents;
  final bool isPaid;
  final String badgeCode; // Automatically XOR-obfuscated in .g.dart!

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
```

The generator evaluates all compile-time constant fields, emits `@pragma('vm:prefer-inline')` switches, XOR-encodes `badgeCode`, rewrites `_MembershipTier` → `MembershipTier`, and automatically injects `_ => throw StateError('')` into internal switches.

### Standard Enum Parity: `.index`, `.debugName`, XOR `.name` & `byName()`

| Member | Default | How it stays stealthy |
|---|---|---|
| `.index` | Enabled (`generateIndex: true`) | Inlined `switch (rawValue)` (`0, 1, 2...`). Completely tree-shaken from `libapp.so` if your app never calls `.index`. |
| `.debugName` | Enabled (`generateDebugName: true`) | Wrapped inside `assert(() { ... }())`. Prints `'admin'` during `flutter run` / `dart test`, and compiles down to `'0x...'` with **zero strings** in release/profile AOT. |
| `.name` & `values.byName()` | Opt-in (`generateName: true`) | Encoded with **HMAC-keyed XOR byte arrays** (`obfuscateNames: true` by default). Zero plain-text enum names appear in `strings` or Blutter's `pp.txt`! Also adds `values.tryByName()` and `values.asNameMap()`. |

> [!WARNING]
> **Security trade-off for `generateName: true`:**
> Even with `obfuscateNames: true` (XOR byte arrays), a determined dynamic analyst hooking `.name` at runtime with Frida or reverse-engineering the decoder routine can recover decoded strings. For maximum protection on sensitive gates, leave `generateName: false`, use integer `toJson()` / `fromJson()`, and rely on `.debugName` for development debugging.

### Native Dart `switch` + Static Exhaustiveness (`check` CLI)

If you prefer native Dart `switch` expressions/statements over `.when()`:

```dart
final message = switch (clearance) {
  SecurityClearance.guest => 'Guest',
  SecurityClearance.operator => 'Operator',
  SecurityClearance.admin => 'Admin',
  SecurityClearance.superAdmin => 'Super Admin',
  _ => throw StateError(''), // Fail-closed fallback
};
```

Because `SecurityClearance` erases to `int`, Dart's compiler requires `_ =>` and will not warn if you add a 5th constant later. Run the built-in static checker locally or in CI:

```bash
dart run stealth_enum_generator:check --strict-strings
```

It catches any missing variant in fail-closed switches (`file:line: Non-exhaustive switch over SecurityClearance: missing case(s) ...`) and audits for plain-text string options (`generateLabel: true`, `obfuscateNames: false`, `obfuscateStringFields: false`).

### Secret key for cryptographic secrecy

For cryptographic resistance against dictionary recovery, supply a secret key (minimum 24 characters recommended):

```dart
@StealthEnum(key: 'REPLACE_WITH_SECRET')
enum _SubscriptionTier {
  free,
  pro,
  enterprise,
}
```

> [!TIP]
> **Preferred Key Configuration:** In production, configure the secret key project-wide in `build.yaml` or via the `STEALTH_ENUM_KEY` CI environment variable so keys are not hardcoded in source files.
>
> *(Documented public placeholder strings are strictly rejected by the generator at compile time. Short keys under 24 characters trigger a warning, or fail the build if `require_key` is enabled. A legacy `seed: int` parameter is also supported as a 32-bit namespace separator, but provides low entropy. Always use `key:` for cryptographic protection).*

### Custom type name

By default, the public extension type name strips the leading `_` from your private enum (`_SecurityClearance` → `SecurityClearance`). You can customize this with `name`:

```dart
@StealthEnum(name: 'AppRole')
enum _RoleInternal {
  user,
  admin,
}
```

### Safe Parsing & Zero-Crash Architecture

1. **Compile-Time Exhaustiveness**: Every branch in `.when()` is `required` (or verified by `stealth_enum_generator:check` for native `switch`).
2. **Safe Parsing from Untrusted Inputs (`tryFromRawValue` / `values.tryByName`)**:
   ```dart
   final role = SecurityClearance.tryFromRawValue(json['clearance']) ?? SecurityClearance.guest;
   ```
3. **Graceful Fallbacks (`maybeWhen`)**:
   ```dart
   role.maybeWhen(
     admin: () => unlockAdminPanel(),
     superAdmin: () => unlockFullAccess(),
     orElse: () => showDefaultView(),
   );
   ```
4. **Instance Validation (`isValid`)**: Verify whether an instance holds a recognized enum constant.
5. **Fail-Closed Security**: Unknown raw integers hitting `.when()` throw `StateError('')` without leaking strings.

### Zero-Overhead JSON Serialization (`toJson` / `toJsonValue` / `fromJson`)

Every generated extension type automatically includes `toJson()`, `toJsonValue(T)` (static), and `fromJson(int)`:

```dart
// Serializes directly to raw integer (0 string overhead, completely stealthy):
final json = {'role': clearance.toJson()}; // → {'role': 0x18C38206}

// Safely deserializes from raw integer, returning null if unknown:
final restored = SecurityClearance.fromJson(json['role'] as int); // → SecurityClearance.admin
```

With `json_serializable` or `freezed`, no custom `JsonConverter` class is required:

```dart
@JsonSerializable()
class UserProfile {
  @JsonKey(
    fromJson: SecurityClearance.fromJson,
    toJson: SecurityClearance.toJsonValue,
  )
  final SecurityClearance? role;

  const UserProfile({required this.role});
  factory UserProfile.fromJson(Map<String, dynamic> json) =>
      _$UserProfileFromJson(json);
  Map<String, dynamic> toJson() => _$UserProfileToJson(this);
}
```

#### String-Based Model Parsing (`firstWhere` / `tryByName`)

If your existing models parse backend string fields with `values.firstWhere(...)` (for example, `'home'` / `'office'`), enable `generateName: true`:

```dart
// ignore_for_file: unused_element, unused_field
import 'package:stealth_enum/stealth_enum.dart';

part 'address_type.g.dart';

@StealthEnum(generateName: true) // Names stored as XOR byte arrays (0 plain-text in pp.txt)
enum _AddressType { home, office }
```

Your existing `fromJson` parsing works unchanged, or you can switch to zero-allocation `tryByName`:

```dart
// 1. Existing style works identically (no refactor required):
type: AddressType.values.firstWhere(
  (e) => e.name == json['type'],
  orElse: () => AddressType.home,
),

// 2. Or zero-allocation lookup (compares against XOR bytes directly):
type: AddressType.values.tryByName(json['type']?.toString() ?? '') ??
    AddressType.home,

// 3. In toJson():
// - If your backend expects strings ('home' / 'office'):
'type': type.name,
// - If your backend expects integers (maximum stealth — leave generateName: false):
'type': type.toJson(),
```

> [!NOTE]
> Because `AddressType` erases to a raw `int` at runtime (`0x...`), writing `'type': type` inside `toJson()` produces an `int`, whereas `'type': type.name` produces `'home'` / `'office'`.

### Explicit Values for Databases & APIs (`@StealthValue`)

If you are persisting enum values in a long-lived database (Hive, SQLite, SharedPreferences) or exchanging them with an external API, use `@StealthValue` to lock exact raw integers:

```dart
@StealthEnum()
enum _PaymentGateway {
  @StealthValue(0x10000001)
  stripe,

  @StealthValue(0x20000002)
  applePay,

  @StealthValue(0x30000003)
  googlePay,
}
```

- **Rename-proof**: Rename `applePay` without changing its stored `0x20000002` integer.
- **Order-proof**: Adding, deleting, or reordering other variants never alters annotated values.

---

## One-Command Migration & Revert CLI (Zero Lock-In)

### Migrate normal Dart enums in seconds (`migrate`)

```bash
# Migrate specific security-sensitive enums (recommended):
dart run stealth_enum_generator:migrate --enums=UserRole,SubscriptionTier

# Or migrate all public enums in lib/ (preview first with --dry-run):
dart run stealth_enum_generator:migrate --dry-run
dart run stealth_enum_generator:migrate

# Also rewrite simple switches into .when() calls:
dart run stealth_enum_generator:migrate --use-when
```

`migrate` automatically:
1. Renames `enum UserRole` → `enum _UserRole`, adds `// ignore_for_file: unused_element, unused_field`, `import`, `part`, and `@StealthEnum()`.
2. Scans your codebase for `.name`, `values.byName()`, `values.firstWhere((e) => e.name == ...)`, `for (final e in Enum.values)`, and `asNameMap()` usage, and auto-enables `generateName: true` when needed.
3. Patches existing `switch` statements/expressions with fail-closed `_ => throw StateError('')` (or rewrites to `.when()` with `--use-when`).

### Revert cleanly anytime (`revert`)

Want to remove `stealth_enum` or `build_runner` later? Zero lock-in:

```bash
# Default: reverts to self-contained enhanced Dart enums
# (preserves rawValue, when, maybeWhen, toJson, fromJson, tryFromRawValue with zero dependencies!)
dart run stealth_enum_generator:revert

# Plain mode: strips stealth helpers and rewrites simple .when() calls back to Dart switches
dart run stealth_enum_generator:revert --plain
```

`revert` renames `_UserRole` → `UserRole`, strips `@StealthEnum` / `@StealthValue`, deletes sole-owned `.g.dart` part files (preserving shared `.g.dart` files used by `json_serializable` / `freezed`), and removes `part` / `import` directives.

---

## Migration Guide (Standard Enum & v2.x → v3.0.0)

### Upgrading from 2.x to 3.0.0

- **Zero hash churn**: All HMAC-SHA256 derived 32-bit hex values are **100% identical** to 2.2.0–2.2.7.
- **Update both packages** in `pubspec.yaml` to `^3.0.0` and re-run `dart run build_runner build --delete-conflicting-outputs`.
- **Reserved names**: `index`, `name`, `debugName`, and `toJsonValue` are now reserved (matching standard Dart `enum` rules). Rename any enum variant named `index`, `name`, `debugName`, or `toJsonValue`.
- **Upgrading from `generateLabel: true` (recommended)**: Switch `@StealthEnum(generateLabel: true)` → `@StealthEnum(generateName: true)` and replace `.label` / `EnumType.byLabel(s)` with standard `.name` / `EnumType.values.byName(s)` (or `tryByName(s)`). By default, `generateName: true` uses XOR byte arrays (`obfuscateNames: true`) so plain-text names stay out of the binary! (`generateLabel` still works if you need backwards compatibility.)
- **Enhanced enums**: If you previously maintained parallel `extension` getters alongside a `@StealthEnum`, you can now place `final` fields, constructors, getters, and methods directly inside the private `_MyEnum`.

### Step-by-step migration from standard enum

**Before** (standard enum):
```dart
// user_role.dart
enum UserRole {
  viewer,
  editor,
  admin,
}
```

**After** (stealth_enum — or run `dart run stealth_enum_generator:migrate`):
```dart
// ignore_for_file: unused_element, unused_field

// user_role.dart
import 'package:stealth_enum/stealth_enum.dart';

part 'user_role.g.dart';   // ← add this

@StealthEnum()             // ← annotate
enum _UserRole {           // ← make private (add _)
  viewer,
  editor,
  admin,
}
```

Then run:
```bash
dart run build_runner build --delete-conflicting-outputs
```

### Pattern matching

| Standard enum | stealth_enum (v3.0.0) |
|---|---|
| `switch (role) { ... }` | `role.when(...)` OR native `switch (role) { ... _ => throw StateError('') }` + `stealth_enum_generator:check` |
| Non-exhaustive `switch` | `.maybeWhen(orElse: ...)` or `switch` with fallback |
| `role == UserRole.admin` | `role == UserRole.admin` ✓ (unchanged) |

### Serialization / JSON

Standard enums are often serialized as strings (`.name`) or sequential indices (`.index`). **For persisted data or APIs, prefer `.toJson()` / `.rawValue` + `fromJson()` / `tryFromRawValue()`** (with `@StealthValue` for schema stability). If a legacy API strictly requires string names, use `@StealthEnum(generateName: true)` so `.name` and `values.byName()` work via XOR-obfuscated byte arrays.

### Logging & debugging

- **Automatic debug logs**: Use `role.debugName`! In debug and test runs it returns `'admin'`; in release AOT binaries (`--release` / `dart compile exe`), Dart strips the `assert()` strings completely and returns `'0x18C38206'`.
- **Production telemetry**: Use `role.rawValue` (hex/int) or XOR-obfuscated `role.name` (`generateName: true`).

### Persistence & Stability Model

`stealth_enum` uses **keyed HMAC-SHA256** over `'$publicName::$fieldName'` to derive constant values.

#### Key Precedence & Security Hierarchy

1. **Enum-level secret key**: `@StealthEnum(key: '...')`
2. **Project-wide secret key**: `build.yaml` option or `STEALTH_ENUM_KEY` environment variable
3. **Enum-level seed**: `@StealthEnum(seed: 0xCAFEBABE)` *(32-bit namespace separator)*
4. **Default salt**: `'stealth_enum:default_salt:0xDEADBEEF'` *(zero-configuration default)*

#### Threat Model: Default Salt vs. `seed` vs. Secret `key`

| Mechanism | Resistance to Dictionary & Rainbow Table Recovery | Best Used For |
|---|---|---|
| **Default Salt** | ⚠️ **Low** — Default salt is public in the open-source generator. | Prototyping and internal enums with no security sensitivity. |
| **`seed: <int>`** | ⚠️ **Low** — 32-bit space ($2^{32} \approx 4.29 \times 10^9$) can be brute-forced. | Preventing accidental value collisions across enums. |
| **`key: '<secret>'`** | 🛡️ **Preimage / Dictionary Resistant** — 128+ bit entropy makes offline hash-to-name dictionary reversal of hex constants infeasible (still pair with server-side enforcement). | **Production security-sensitive enums (roles, entitlements, feature flags).** |

Generate a 24-character random URL-safe secret in your terminal:
```bash
python3 -c "import secrets; print(secrets.token_urlsafe(24))"
```

Configure globally in `build.yaml` or via CI environment variables:
```yaml
targets:
  $default:
    builders:
      stealth_enum_generator:stealth_enum:
        options:
          key: "REPLACE_WITH_SECRET"
          require_key: true
          forbid_plaintext_strings: true
```

```bash
export STEALTH_ENUM_KEY="$(python3 -c 'import secrets; print(secrets.token_urlsafe(24))')"
export STEALTH_ENUM_REQUIRE_KEY="1"
export STEALTH_ENUM_FORBID_PLAINTEXT="1"
dart run build_runner build --delete-conflicting-outputs
```

> [!NOTE]
> **Build Caching Notice:** Whenever you set, change, or rotate keys in environment variables, run `dart run build_runner clean` first.

### Common patterns side-by-side

```dart
// ┌─────────────────────────────┬──────────────────────────────────────────────┐
// │  Standard Dart enum         │  stealth_enum (v3.0.0)                       │
// ├─────────────────────────────┼──────────────────────────────────────────────┤
// │  role == UserRole.admin     │  role == UserRole.admin          (same ✓)   │
// │  UserRole.values            │  UserRole.values                 (same ✓)   │
// │  role.index                 │  role.index                      (same ✓)   │
// │  role.name                  │  role.name   (XOR-encoded if generateName)   │
// │  UserRole.values.byName(s)  │  UserRole.values.byName(s)       (same ✓)   │
// │  (debugging / logs)         │  role.debugName  (stripped in release AOT)   │
// │  UserRole.values[i]         │  UserRole.tryFromRawValue(i)    (returns T?)│
// │  switch (role) { ... }      │  role.when(...)  or  switch + check CLI      │
// │  role.toJson()              │  role.toJson()   (always emitted, returns int)│
// │  UserRole.fromJson(i)       │  UserRole.fromJson(i)           (returns T?)│
// └─────────────────────────────┴──────────────────────────────────────────────┘
```

---

## Generated Output

Here is what `stealth_enum_generator` v3.0.0 produces in `security_clearance.g.dart`:

```dart
// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'security_clearance.dart';

// **************************************************************************
// StealthEnumGenerator
// **************************************************************************

extension type const SecurityClearance._(int rawValue) {
  static const SecurityClearance guest = SecurityClearance._(0x5B7DA15D);
  static const SecurityClearance operator = SecurityClearance._(0x44EE678C);
  static const SecurityClearance admin = SecurityClearance._(0x18C38206);
  static const SecurityClearance superAdmin = SecurityClearance._(0x59EA165F);

  const factory SecurityClearance.fromRawValue(int rawValue) =
      SecurityClearance._;

  static SecurityClearance? tryFromRawValue(int rawValue) {
    return switch (rawValue) {
      0x5B7DA15D => guest,
      0x44EE678C => operator,
      0x18C38206 => admin,
      0x59EA165F => superAdmin,
      _ => null,
    };
  }

  bool get isValid => tryFromRawValue(rawValue) != null;

  int toJson() => rawValue;
  static int toJsonValue(SecurityClearance value) => value.rawValue;
  static SecurityClearance? fromJson(int rawValue) => tryFromRawValue(rawValue);

  static const List<SecurityClearance> values = [
    guest,
    operator,
    admin,
    superAdmin,
  ];

  @pragma('vm:prefer-inline')
  int get index => switch (rawValue) {
        0x5B7DA15D => 0,
        0x44EE678C => 1,
        0x18C38206 => 2,
        0x59EA165F => 3,
        _ => throw StateError(''),
      };

  String get debugName {
    var resolved = '';
    assert(() {
      resolved = switch (rawValue) {
        0x5B7DA15D => 'guest',
        0x44EE678C => 'operator',
        0x18C38206 => 'admin',
        0x59EA165F => 'superAdmin',
        _ => 'unknown',
      };
      return true;
    }());
    if (resolved.isNotEmpty) return resolved;
    return '0x${rawValue.toRadixString(16).toUpperCase().padLeft(8, '0')}';
  }

  @pragma('vm:prefer-inline')
  R when<R>({ ... }) { ... }

  @pragma('vm:prefer-inline')
  R maybeWhen<R>({ ... }) { ... }
}
```

## Empirical AOT Verification Benchmark

The workspace includes an empirical verification script comparing standard Dart enums against `@StealthEnum` (including enhanced enums with XOR `.name`, `byName()`, `.index`, `.debugName`, and XOR `String` fields):

```bash
# 1. Desktop AOT verification (verifies Dart VM Object Pool string erasure with stripped symbols):
bash scripts/verify_aot_strings.sh

# 2. Real Flutter arm64 release APK verification with custom enum strings:
CONTROL_APK="old_release.apk" bash scripts/verify_aot_strings.sh --flutter /path/to/flutter_project "myRole,myTier,myFlag"
```

Actual benchmark terminal output:
```text
╔══════════════════════════════════════════════════════════════╗
║    stealth_enum — Empirical AOT String Removal Benchmark     ║
║       Side-by-Side Control (Standard Enum) vs @StealthEnum   ║
╚══════════════════════════════════════════════════════════════╝

[INFO]  Dart SDK     : 3.13.3
[INFO]  Workspace    : /path/to/stealth_enum_workspace
[INFO]  Build cache  : /path/to/stealth_enum_workspace/.aot_verify_build

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
[PHASE 1/2] CONTROL TARGET: Compiling Standard Dart Enum to AOT...
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
[OK] Control binary compiled: 5.2M (symbols stripped to separate file)

Scanning control binary for standard enum strings...
  [CONFIRMED LEAK] Standard enum identifier 'superAdmin' FOUND in AOT binary
  [CONFIRMED LEAK] Standard enum identifier 'StandardClearance' FOUND in AOT binary
✓ Control verified: Standard Dart enums leak plain-text identifiers into compiled AOT binaries.

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
[PHASE 2/2] STEALTH TARGET: Compiling @StealthEnum to AOT...    
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Resolving dependencies & compiling stealth binary (with -S symbols stripped)...
[OK] Stealth binary compiled: 5.3M (symbols stripped to separate file)

Scanning stealth binary for private enum identifiers...
  [PASS] Sensitive string ABSENT from binary: 'superAdmin'
  [PASS] Sensitive string ABSENT from binary: 'trial'
  [PASS] Sensitive string ABSENT from binary: 'cancelled'
  [PASS] Sensitive string ABSENT from binary: '_SecurityClearance'
  [PASS] Sensitive string ABSENT from binary: '_SubscriptionStatus'
  [PASS] Sensitive string ABSENT from binary: '_MembershipTier'
  [PASS] Sensitive string ABSENT from binary: 'zqCanaryBadgeFree'
  [PASS] Sensitive string ABSENT from binary: 'zqCanaryBadgePro'
  [PASS] Sensitive string ABSENT from binary: 'zqCanaryBadgeEnterprise'

══════════════════════════════════════════════════════════════
BENCHMARK RESULTS SUMMARY:
  • Control Target (Standard Enum) : LEAKED 2 identifier string(s) into binary
  • Stealth Target (@StealthEnum)  : 0 LEAKS — all 9 identifiers erased
══════════════════════════════════════════════════════════════

✓ ALL EMPIRICAL AOT TESTS PASSED.
  @StealthEnum completely eliminates enum identifier metadata from AOT binaries.
```

## API Reference

### `@StealthEnum`

| Parameter | Type | Default | Description |
|---|---|---|---|
| `name` | `String?` | `null` | Custom name for the generated extension type. Defaults to stripping the leading `_` from the enum name. |
| `key` | `String?` | `null` | High-entropy secret key string for cryptographic HMAC-SHA256 derivation & XOR encoding. Can also be configured in `build.yaml` or via `STEALTH_ENUM_KEY`. |
| `seed` | `int?` | `null` | Custom 32-bit integer seed for deterministic salt customization. Use `key` for cryptographic secrecy. |
| `generateWhen` | `bool` | `true` | Generates `.when()` and `.maybeWhen()` inlined pattern matching helpers. |
| `generateIndex` | `bool` | `true` | Generates inlined `.index` getter (`0..n-1`), tree-shaken if unused. |
| `generateDebugName` | `bool` | `true` | Generates `assert()`-guarded `.debugName` getter (strings stripped in release AOT). |
| `generateName` | `bool` | `false` | Generates `.name` and `Iterable<T>` extensions (`byName`, `tryByName`, `asNameMap`). |
| `obfuscateNames` | `bool` | `true` | Stores `.name` / `byName()` as HMAC-keyed XOR integer byte arrays when `generateName: true`. |
| `obfuscateStringFields` | `bool` | `true` | Stores `String` instance fields on enhanced enums as HMAC-keyed XOR integer byte arrays. |
| `generateLabel` | `bool` | `false` | Legacy plain-text `.label` and `byLabel()` helpers. Prefer `generateName` instead. |

### `@StealthValue`

| Parameter | Type | Description |
|---|---|---|
| `value` | `int` | Explicit raw integer value assigned to an individual enum constant (`>= 0x1000`, `<= 0xFFFFFFFF`). |

### Generated Extension Type

| Member | Type | Description |
|---|---|---|
| `rawValue` | `int` | The underlying 32-bit obfuscated integer value. |
| `values` | `List<T>` | List of all enum variants in declaration order. |
| `index` | `int` | *(generateIndex: true)* Declaration order index (`0..n-1`), tree-shaken if unused. |
| `debugName` | `String` | *(generateDebugName: true)* Variant name in debug/test mode; hex `'0x...'` in release AOT. |
| `name` | `String` | *(generateName: true)* Constant name (XOR-obfuscated by default). |
| `values.byName(String)` | `T` | *(generateName: true)* Looks up variant by name, throwing `ArgumentError` if absent. |
| `values.tryByName(String)` | `T?` | *(generateName: true)* Null-safe lookup by name. |
| `values.asNameMap()` | `Map<String, T>` | *(generateName: true)* Maps constant names to enum values. |
| `fromRawValue(int)` | `const factory` | Creates an extension type instance from a raw integer value. |
| `tryFromRawValue(int)` | `static T?` | Safely parses a raw integer, returning `null` if unknown. |
| `isValid` | `bool` | Returns `true` if this instance holds a recognized enum variant. |
| `toJson()` | `int` | Serializes to raw integer for JSON/storage (0 string overhead). |
| `toJsonValue(T)` | `static int` | Static serializer for `@JsonKey(toJson: T.toJsonValue)`. |
| `fromJson(int)` | `static T?` | Deserializes from a raw JSON integer (0 string overhead). |
| `when<R>(...)` | `R` | Inlined exhaustive pattern matching covering all variants. |
| `maybeWhen<R>(...)` | `R` | Inlined partial pattern matching with a required `orElse` fallback. |
| `label` / `byLabel` | `String` / `static T?` | *(generateLabel: true)* Legacy plain-text label helpers. |

## Under the Hood

- **Pure Extension Type:** Dart 3.3 `extension type` compiles directly to `int` with zero heap allocation and zero pointer indirection.
- **Tree-Shaking:** Because the source enum is private and never instantiated, Dart AOT completely removes the original enum declaration, constructors, and string table from `libapp.so`.
- **XOR Byte-Array String Protection:** When `generateName: true` or enhanced `String` fields are used, strings are encoded at build time into `const <int>[...]` UTF-16 XOR arrays keyed per constant via HMAC-SHA256 — leaving zero plain-text string literals in `pp.txt`.
- **Decompiler Neutralization:** Conventional decompilers (Blutter, Ghidra) see isolated 32-bit integer comparisons (`CMP W0, #0x7C06254C`) instead of sequential jump tables or plain-text anchors.
- **Fail-Closed Security:** Wildcard branches throw `StateError('')` without leaking strings.

## Running the example

```bash
cd example
dart pub get
dart run build_runner build --delete-conflicting-outputs
dart test
```

## Contributing

PRs and issues are welcome! Please open an issue first for significant changes.

## License

Made with 💛 by [aslamambiloly](https://github.com/aslamambiloly) © 2026
