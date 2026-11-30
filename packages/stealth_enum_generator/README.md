
<p align="center">
  <a href="https://pub.dev/packages/stealth_enum_generator"><img src="https://img.shields.io/pub/v/stealth_enum_generator.svg" alt="pub version"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT"></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/Dart-3.3%2B-blue?logo=dart" alt="Dart"></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.19%2B-blue?logo=flutter" alt="Flutter"></a>
  <br>
  <a href="https://codecov.io/gh/aslamambiloly/stealth_enum_workspace"><img src="https://codecov.io/gh/aslamambiloly/stealth_enum_workspace/graph/badge.svg" alt="codecov"></a>
</p>

<p align="center">
  <a href="https://ko-fi.com/N7K021PF59"><img src="https://raw.githubusercontent.com/aslamambiloly/curved_navigation_bar_pro/main/doc/coffee.png" alt="Support me on Ko-fi" width="400"></a>
</p>

The companion `build_runner` code generator and CLI toolkit for [`stealth_enum`](https://pub.dev/packages/stealth_enum).

This package transforms `@StealthEnum()` annotated private Dart enums (including enhanced enums with fields, constructors, getters, and methods) into zero-cost, obfuscated Dart 3 extension types as a defense-in-depth layer against static AOT analysis (REA, Blutter, Ghidra).

## Getting started

Add `stealth_enum_generator` to your `dev_dependencies` alongside `build_runner`, and `stealth_enum` to your `dependencies`:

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

## Built-in CLI Tools (Zero Friction & Zero Lock-In)

`stealth_enum_generator` v3.0+ includes three AST-powered CLI tools so teams never feel slowed down or locked in:

```bash
# 1. Migrate standard enums in lib/ to @StealthEnum
#    (auto-detects .name, values.byName, and values.firstWhere((e) => e.name == ...))
dart run stealth_enum_generator:migrate --enums=SubscriptionTier,UserRole

# 2. Verify native switch exhaustiveness & audit plain-text string leaks in CI
dart run stealth_enum_generator:check --strict-strings

# 3. Cleanly revert back to standalone Dart enums (zero dependencies left behind)
dart run stealth_enum_generator:revert
# Or strip all helper methods and rewrite simple .when() calls back to Dart switches:
dart run stealth_enum_generator:revert --plain
```

## Configuring a Secret Key & Security Guards (build.yaml or Environment)

To ensure mathematical irreversibility against dictionary attacks without hardcoding secret strings in Dart files, configure project-wide options in `build.yaml`:

```yaml
targets:
  $default:
    builders:
      stealth_enum_generator:stealth_enum:
        options:
          key: "REPLACE_WITH_SECRET"
          require_key: true              # Fails build if key is absent or < 24 chars
          forbid_plaintext_strings: true # Fails build if generateLabel: true or obfuscateNames: false
```

Or pass options dynamically via environment variables in CI:

```bash
# Recommended CI guard to enforce key strength and reject placeholders:
[[ "${STEALTH_ENUM_KEY:-}" =~ ^[A-Za-z0-9+/=_-]{32,}$ ]] || { echo "weak or missing key"; exit 1; }
LOWER_KEY="$(echo "${STEALTH_ENUM_KEY:-}" | tr '[:upper:]' '[:lower:]')"
case "$LOWER_KEY" in *replace*|*example*|*your*|*change*|*secret*) echo "placeholder-looking key: $STEALTH_ENUM_KEY"; exit 1;; esac

export STEALTH_ENUM_KEY
export STEALTH_ENUM_REQUIRE_KEY="1"
export STEALTH_ENUM_FORBID_PLAINTEXT="1"
dart run build_runner build --delete-conflicting-outputs
```

> [!CAUTION]
> **Enforce `require_key: true` in CI & Placeholder Protection:**
> Documented public placeholders and derivative patterns (such as `'REPLACE_WITH_SECRET'`, `'REPLACE_WITH_SECRET_KEY_FOR_PROD'`, `'your-project-secret-salt-here-or-env'`, or `'YOUR_HIGH_ENTROPY_BUILD_SECRET'`) are strictly rejected by the generator at compile time. When `require_key` is enabled, keys shorter than 24 characters will fail the build with an error.

> [!NOTE]
> `build_runner` does not track changes in environment variables automatically across runs. After changing or rotating keys, run `dart run build_runner clean`.

## How it works

`StealthEnumGenerator` extends `GeneratorForAnnotation<StealthEnum>` from `source_gen`:

1. **Validation**: Inspects `@StealthEnum()` annotations, enforces private declarations (`_` prefix) to guarantee AOT tree-shaking, validates reserved member names (including `index`, `name`, `debugName`, `toJsonValue`, `fromRawValue`, `when`), and enforces range checks on `@StealthValue`.
2. **Enhanced Enum Extraction**: Evaluates `final` instance fields via `DartObject`, XOR-obfuscates `String` fields (`obfuscateStringFields: true`), ports custom getters/methods/static members/factories, and injects fail-closed wildcards into internal switches.
3. **Entropy & Value Generation**: Derives collision-free, deterministic 32-bit hex values using **keyed HMAC-SHA256** over `'$publicName::$fieldName'`. Each constant is derived independently: inserting, removing, or reordering constants never shifts untouched values. Supports `@StealthValue(int)` for explicit frozen overrides.
4. **Extension Type Synthesis**: Emits `extension type const <Name>._(int rawValue)` with constants, `values`, `.index`, `assert()`-guarded `.debugName`, optional XOR-obfuscated `.name` + `Iterable<T>.byName()` / `tryByName()` / `asNameMap()`, `tryFromRawValue()`, `isValid`, `toJson()`, `toJsonValue()`, `fromJson()`, and inlined `.when()` / `.maybeWhen()`.
5. **Fail-Closed Security**: Emits explicit hex cases and fail-closed wildcards (`_ => throw StateError('')`) to guarantee unknown values never execute privileged branches.
6. **Shared Pipeline Integration**: Built with `SharedPartBuilder` so it seamlessly shares `.g.dart` files with `json_serializable`, `freezed`, and other generators.

For full documentation, migration guides, and examples, see the [stealth_enum README](https://pub.dev/packages/stealth_enum).

## Contributing

PRs and issues are welcome! Please open an issue first for significant changes.

## License

Made with 💛 by [aslamambiloly](https://github.com/aslamambiloly) © 2026
