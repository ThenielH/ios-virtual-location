# Contributing to PinLock

Contributions are welcome — bug fixes, UI improvements, documentation updates, and `rust-core` / `pinlock-cli` enhancements!

## Repository Structure

- `rust-core/` — Static Rust library (`pinlock_core`) providing Clash Mi loopback YAML generation, WireGuard `boringtun` UDP packet reflection, Apple Remote Pairing TLS-PSK CDTunnel + RSD client, DDI downloader/mounter, and location simulation supervisor.
- `ios-app/` — SwiftUI + MapKit iOS app (minimum target iOS 17.0, `SWIFT_VERSION: 5.0`), generated from `ios-app/project.yml` via [XcodeGen](https://github.com/yonaskolb/XcodeGen).
- `pinlock-cli/` — Cross-platform USB companion setup & diagnostic CLI (`PinLock-Setup`).

## Prerequisites

- **Rust** (`rustup`) with iOS targets as needed:
  - Physical iPhone: `rustup target add aarch64-apple-ios`
  - iOS Simulator (Apple Silicon Mac): `rustup target add aarch64-apple-ios-sim`
  - iOS Simulator (Intel Mac): `rustup target add x86_64-apple-ios`
- **macOS + Xcode** + **XcodeGen** (`brew install xcodegen`) to build `ios-app/`.

## Running Tests & Local Builds

### 1. Rust Core & CLI Tests (Windows, macOS, or Linux)

```bash
cd rust-core && cargo test --locked
cd ../pinlock-cli && cargo test --locked
```

`Cargo.lock` files are committed on purpose; if you change dependencies, commit the updated lockfile and run `cargo audit` in both crates.

Check formatting and lints:

```bash
cargo clippy --all-targets
```

### 2. Building the iOS App on macOS (Simulator or Device)

Build `rust-core` for your target architecture (`IPHONEOS_DEPLOYMENT_TARGET=17.0`), generate `PinLock.xcodeproj`, and build with `xcodebuild`:

```bash
# Example for iOS Device:
cd rust-core
IPHONEOS_DEPLOYMENT_TARGET=17.0 cargo build --release --target aarch64-apple-ios

# Or for iOS Simulator (Intel x86_64 shown; use aarch64-apple-ios-sim on Apple Silicon):
IPHONEOS_DEPLOYMENT_TARGET=17.0 cargo build --release --target x86_64-apple-ios

cd ../ios-app
xcodegen generate
open PinLock.xcodeproj
```

For an unsigned command-line device build (matching CI):

```bash
xcodebuild \
  -project ios-app/PinLock.xcodeproj \
  -scheme PinLock \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  AD_HOC_CODE_SIGNING_ALLOWED=YES \
  build
```

## Contribution Rules & Privacy Checklist

1. **Maintain iOS 17.0 Compatibility:** Guard any iOS 26+ APIs (such as Liquid Glass or `MKReverseGeocodingRequest`) with `if #available(iOS 26, *)` and keep Material / `CLGeocoder` fallbacks working.
2. **Keep Bundle IDs Generic:** Never commit Apple Team IDs, `.mobileprovision` profiles, `.p12` certificates, or personal email addresses. Keep `PRODUCT_BUNDLE_IDENTIFIER` as `org.pinlock.app`.
3. **Never Commit Pairing Files or Keys:** Never commit `.rppairing`, `.mobiledevicepairing`, `wg_keys.json`, `.conf`, or local user paths.
4. **Update `PinLock.xcodeproj` via `project.yml`:** `PinLock.xcodeproj` is gitignored — make target/build changes in `ios-app/project.yml` instead.
5. **Run CI Checks:** Pull requests to `main` automatically run `rust-core` tests, `pinlock-cli` tests, unsigned `PinLock.ipa` compilation, and Windows + macOS CLI builds.

## Pull Request Workflow

1. Fork the repository and create a topic branch from `main`.
2. Make focused changes and add tests for Rust logic or coordinate/config parsing where applicable.
3. Verify `cargo test` passes and `README.md` anchor links remain valid if you edited docs.
4. Open a Pull Request describing what changed, what was tested (Simulator, unit tests, or real iPhone + iOS version), and any UI screenshots if applicable.
