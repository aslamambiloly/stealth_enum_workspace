## 3.0.3

* **Documentation**: Standardized version references across the README (`v3.0+`, `v2.x → v3.x`, `^3.0.3`) and `llms.txt` to eliminate stale `v3.0.0` labels, and removed em dashes throughout the README for cleaner formatting.

## 3.0.2

* **Documentation**: Added an upfront **Threat Model: What It Raises the Cost Of vs. What It Doesn't** section to the README and `llms.txt`, explicitly framing `stealth_enum` as a narrow static-analysis hardening layer and noting that client-side gates remain bypassable at runtime (e.g., via Frida) and require server-side enforcement.
* **Tone & Framing**: Tightened marketing copy across READMEs and `llms.txt` to accurately reflect defense-in-depth trade-offs alongside AOT string removal, exhaustiveness alternatives, and persistence considerations.

## 3.0.1

* **Documentation**: Added String-Based Model Parsing guide (`values.firstWhere((e) => e.name == ...)` and zero-allocation `values.tryByName(...)` alongside `toJson()` `.name` vs integer serialization) to README and `llms.txt`.
* **Test Coverage**: Expanded runtime integration tests across example extension types (94.92% example coverage, 100% annotation coverage).

## 3.0.0

### Major Release: Drop-In Standard Enum Ergonomics, Enhanced Enums & Zero Lock-In

* **Full Enhanced-Enum Parity**: `@StealthEnum` private enums now support `final` instance fields, `const` constructors, custom getters, instance methods, operators, static constants/methods, and factory constructors. Constant fields are synthesized into `@pragma('vm:prefer-inline')` switches on the generated extension type, and exhaustive switches inside custom methods automatically receive fail-closed fallbacks.
* **XOR-Obfuscated String Fields (`obfuscateStringFields: true`)**: Compile-time `String` fields on enhanced enums are stored as HMAC-keyed XOR integer byte arrays by default so plain-text strings stay out of the AOT Object Pool (`pp.txt`).
* **Standard Enum API Names**:
  * **`.index`** (`generateIndex: true` default): Declaration-order integer index (`0, 1, 2...`), completely tree-shaken from release binaries unless called.
  * **`.debugName`** (`generateDebugName: true` default): Wrapped in `assert(...)` so debug/test builds print readable variant names while release/profile AOT binaries completely strip the string table and return hex (`0x...`).
  * **`.name` & `values.byName()` / `tryByName()` / `asNameMap()`** (`generateName: true`, default `false`): Stored as HMAC-keyed XOR byte arrays (`obfuscateNames: true` by default) for zero plain-text identifiers in `strings` / Blutter `pp.txt`.
  * **`toJsonValue(T)`**: Static serializer matching `toJson()` for zero-boilerplate `@JsonKey(fromJson: T.fromJson, toJson: T.toJsonValue)` integration with `json_serializable` / `freezed`.
* **Legacy Compatibility**: `generateLabel` continues working for 2.x callers, while `generateName: true` (XOR-obfuscated) is now recommended instead.
* **Zero Constant Churn**: HMAC-SHA256 value derivation remains 100% identical to 2.2.0–2.2.7.

### Breaking Changes
* **Expanded Reserved Member Names**: `index`, `name`, `debugName`, and `toJsonValue` are now reserved alongside `when`, `maybeWhen`, `rawValue`, `values`, `isValid`, `fromRawValue`, `tryFromRawValue`, `fromJson`, `toJson`, `label`, `byLabel`, and `orElse` (aligning with standard Dart `enum` restrictions).
* Requires `stealth_enum_generator: ^3.0.0`.

## 2.2.7

### Hardening & Portability
* **CI Secret Key Guard & Placeholder Rejection**: Hardened CI secret key strength step with POSIX-portable lowercase casing (`tr '[:upper:]' '[:lower:]'`) to prevent bash substitution syntax errors across platforms. Added derivative placeholder pattern checking to prevent example keys in production builds.
* **AOT Verifier Verdict Precedence**: Refined empirical AOT verification script (`scripts/verify_aot_strings.sh`) so that failure detection strictly precedes zero-pass checks, and leak summary tables accurately report detected leaks without conflicting zero-leak claims.
* **Documentation & Examples**: Updated LLM references and examples to use high-entropy 32-bit hex constants (`>= 0x10000000`).
* **Zero Constant Churn**: 100% constant value backwards compatible with 2.2.0 through 2.2.6.

## 2.2.6

### Hardening & Verifier Integrity
* **AOT Verifier Strict Leak Detection**: Fixed empirical AOT benchmark (`scripts/verify_aot_strings.sh`) so that any sensitive string presence in the stealth build is strictly counted as a failure (`[FAIL]`) rather than `[AMBIGUOUS]`. If also present in the control build, it provides actionable advice to isolate via canary identifiers (`zqCanary$s`). Enforces failure if 0 strings are verified.
* **CI Secret Key Enforcement**: Added automated verification of the 32-character secret key regex guard in GitHub Actions CI workflow.
* **Zero Constant Churn**: 100% constant value backwards compatible with 2.2.0 through 2.2.5.

## 2.2.5

### Security & CI Hardening
* **Placeholder Key Protection**: Documented compile-time rejection of documented public placeholder keys by `stealth_enum_generator`.
* **CI Regex Key Guard**: Documented recommended CI key strength verification (`[[ "${STEALTH_ENUM_KEY:-}" =~ ^[A-Za-z0-9_-]{32,}$ ]]`) to enforce high entropy before code generation.
* **Fingerprint Baseline Auditing**: Clarified fingerprint auditing procedures with `grep -rh "Key fingerprint" lib | sort -u`.
* **Documentation Links**: Corrected Table of Contents navigation link to secret key configuration.
* **Zero Constant Churn**: 100% constant value backwards compatible with 2.2.0, 2.2.1, 2.2.2, 2.2.3, and 2.2.4.

## 2.2.4

### Security & Hardening
* **Documentation refinement**: Clarified feature table conditions and updated security recommendations to emphasize secret `key:` (min 24 chars) over low-entropy 32-bit `seed:`.
* **Zero hash churn**: 100% byte-for-byte backwards compatible with 2.2.0, 2.2.1, 2.2.2, and 2.2.3.

## 2.2.3

### Fixes & Compatibility
* **Dependency lower bounds**: Raised `meta` dependency lower-bound constraint to `>=1.14.0 <2.0.0` (from `>=1.9.0`) so that `TargetKind.enumValue` is recognized during `dart pub downgrade`, resolving pana downgrade analysis errors and achieving a 160/160 pub score.
* **Documentation**: Cleaned up dartdoc bracket references to eliminate all doc generation warnings.
* **Zero hash churn**: 100% byte-for-byte backwards compatible with 2.2.0, 2.2.1, and 2.2.2.

## 2.2.2

### Security & CI Transparency
* Documented `require_key: true` option in `build.yaml` and `STEALTH_ENUM_REQUIRE_KEY="1"` CI environment variable to prevent silent fallbacks to the public default salt.
* Documented `dart run build_runner clean` recommendation for key rotation and caching awareness.
* Documented generated key fingerprint auditing (`// Key fingerprint: <8-char hex>`).
* Enhanced AOT empirical verification documentation with `STEALTH_STRINGS` and `CONTROL_APK` comparison instructions.
* Zero hash churn: 100% byte-for-byte backwards compatible with 2.2.0 and 2.2.1.

## 2.2.1

### Documentation & Security Transparency
* Enhanced documentation and docstrings detailing the security boundaries between default salt, 32-bit `seed`, and secret `key`.
* Documented mathematical irreversibility of keyed HMAC-SHA256 when configured with high-entropy secret keys against dictionary and rainbow-table attacks.
* Documented project-wide key configuration via `build.yaml` (`options.config['key']`) and `STEALTH_ENUM_KEY` CI environment variable.
* Added security warning regarding 32-bit brute-force vulnerability of integer `seed:` values (~1.7h search space on a single CPU core).
* Updated empirical verification script and sample output.
* **Zero hash churn**: HMAC-SHA256 derivation is 100% identical and backwards-compatible with 2.2.0.

## 2.2.0

### Security & Hardening
* Added `key: String?` parameter to `@StealthEnum(key: '...')` for custom keyed HMAC derivation.
* Hashing upgraded from linear FNV-1a to **keyed HMAC-SHA256**: satisfies the strict avalanche criterion and eliminates XOR differential attacks (`valA ^ valB` no longer cancels the key or enum name).
* Added range validation to `@StealthValue`: values must be positive 32-bit unsigned integers (`0x0` to `0xFFFFFFFF`), requiring `>= 0x1000` to prevent low sequential jump tables.
* Added compile-time validation enforcing private enums (leading `_`) to ensure Dart AOT tree-shaking.
* Added compile-time check preventing constant names from colliding with generated extension type members.

> **Migration from 2.0.x / 2.1.0:** The HMAC-SHA256 upgrade modifies the derived integer values for un-annotated constants. If you persisted 2.0.x / 2.1.0 raw integer values into databases or storage, freeze those values using `@StealthValue(0x...)` before regenerating.

## 2.1.0

### New Features
* Added `@StealthValue(int value)` annotation: assign explicit, frozen raw integer values to specific enum constants (e.g., for backwards compatibility with backend API contracts or databases).
* Decoupled `toJson()` and `fromJson(int)` from `generateLabel`: integer-based serialization helpers are now generated by default on all extension types with zero string footprint.
* Deterministic 32-bit FNV-1a hashing replaces SDK-dependent `hashCode`: constant values are generated using `(seed ?? 0xDEADBEEF) ^ fnv1a(publicName) ^ fnv1a(fieldName)`. Each constant is computed independently—inserting, removing, or reordering enum constants no longer shifts the values of existing constants.
* Empirical verification: Side-by-side verification script (`scripts/verify_aot_strings.sh`) compares standard enum vs StealthEnum binaries, confirming that standard enums leak their identifiers while StealthEnum leaves zero strings in AOT output.

## 2.0.1

* Updated package-level `llms.txt` with complete 2.0.x feature documentation, migration guide, JSON serialization patterns, and safe parsing guarantees.
* Synchronized documentation and examples across the package.

## 2.0.0

### New Features
* Added `generateLabel` annotation parameter (default `false`). When enabled, the generator emits `.label` getter, `byLabel(String)`, `toJson()`, and `fromJson(int)` helpers — equivalent to `.name`, `byName()`, and JSON converters on standard enums.
* Added comprehensive **Migration Guide** in README covering pattern matching, JSON serialization (including `json_serializable` custom converter pattern), logging, persistence, and side-by-side standard enum → stealth_enum cheatsheet.
* Added **AOT Verification Script** (`scripts/verify_aot_strings.sh`) that compiles the example to a native AOT binary and asserts all enum identifier strings are absent using the `strings` CLI tool.
* Updated feature table to include Safe Parsing row comparing `tryFromRawValue` vs `byName` (which throws on unknown values).

### Breaking Changes
* Generator version constraint updated: `stealth_enum_generator: ^2.0.0` requires `stealth_enum: ^2.0.0`. Update both packages together.

## 1.0.5


* Added `tryFromRawValue()` for safe, null-returning parsing of untrusted inputs (APIs, JSON, databases) to prevent runtime crashes.
* Added `isValid` boolean getter to verify if an instance holds a recognized enum variant.
* Documented compile-time and runtime safety guarantees in README and llms.txt.

## 1.0.4

* Hardened generated pattern matching: all cases are now explicit and wildcard branches fail closed.
* Updated documentation and examples.

## 1.0.3

* Added unit test suite for `StealthEnum` annotation.
* Enhanced example and documentation.
* Updated CI/CD workflow actions.

## 1.0.1

* Improved README formatting and line breaks in documentation.
* Updated badges and preview graphics.

## 1.0.0

* Production ready 1.0.0 release.
* Zero runtime overhead and complete enum metadata erasure in Flutter AOT binaries.
* Full compatibility with Dart 3.3+ and Flutter 3.19+.

## 0.1.1

* Added package example in `example/example.dart`.
* Added dartdoc comments for `StealthEnum` constructor.
* Refined package description to adhere to pub.dev length guidelines.

## 0.1.0

* Initial release.
* `@StealthEnum` annotation with `seed`, `generateWhen`, and `name` parameters.
* Dart 3.3+ `extension type` output backed by deterministic, collision-free 32-bit hex integers.
* Inlined exhaustive `.when()` and `.maybeWhen()` helpers with `@pragma('vm:prefer-inline')`.
* No `StateError` strings in the binary — final `when` branch uses wildcard `_ =>`.
* Compatible with `SharedPartBuilder` alongside `json_serializable`, `freezed`, and `riverpod_generator`.
