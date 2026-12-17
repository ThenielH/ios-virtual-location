# Security Policy

## Scope & Architecture

PinLock is a local-only developer utility:
- Pairing keys (`.rppairing`) and WireGuard keys (`wg_keys.json`) stay locally inside the iPhone app sandbox and never touch any external PinLock server. They are stored in the app's private `Application Support/PinLockData` folder (owner-only `0600` files), which is **not** visible in the Files app or Finder file sharing and is excluded from iCloud/computer backups.
- `Documents/PinLockData` is only a short-lived inbox for `PinLock-Setup`'s USB push: PinLock validates a pushed `rp_pairing.plist`, moves it into private storage, and deletes the visible copy within a few seconds.
- `PinLock-Setup` writes its backup `PinLock.rppairing` with owner-only (`0600`) permissions on macOS.
- Both Clash Mi (`PinLock-ClashMi.yaml`) and WireGuard (`PinLock.conf`) loop only `/32` traffic targeting the device's local Apple pairing tunnel (`10.7.0.1/32` or `198.19.0.1/32`), leaving normal internet traffic untouched.
- Diagnostic logs in **Settings → Advanced & Diagnostics** never log pairing keys, private keys, or credentials, and round locked coordinates to ~100 m so logs pasted into public issues don't reveal exact locations.
- The Developer Disk Image download is checked against the SHA-384 digests in its `BuildManifest.plist` before use (iOS additionally verifies Apple's signed personalization ticket when mounting).

## Supply Chain

- `Cargo.lock` files are committed and CI builds with `--locked`; third-party GitHub Actions are pinned to commit SHAs.
- CI jobs run with a read-only `GITHUB_TOKEN`; only the tag-triggered `release` job gets `contents: write`.
- A `dependency-audit` CI job runs `cargo audit`. Reviewed, non-applicable advisories are listed with justification in `rust-core/.cargo/audit.toml` and `pinlock-cli/.cargo/audit.toml`.
- See [SECURITY_AUDIT.md](SECURITY_AUDIT.md) for the most recent audit.

## Supported Versions

Only the latest tagged release on `main` receives security fixes and build updates.

## Reporting a Vulnerability

If you discover a security issue (such as credential exposure, unintended traffic routing, unsafe FFI memory handling in `rust-core`, or privilege/file handling issues in `pinlock-cli`):

- **Do not** post sensitive exploit details or personal pairing artifacts in public issues.
- Open a private **GitHub Security Advisory** via the repository's **Security → Advisories → Report a vulnerability** tab (if enabled), or open a minimal issue requesting a private channel without including sensitive payloads.
- Include steps to reproduce, affected version/commit, and potential impact so maintainers can respond quickly.
