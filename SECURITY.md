# Security Policy

## Scope & Architecture

PinLock is a local-only developer utility:
- Pairing keys (`.rppairing`) and WireGuard keys (`wg_keys.json`) stay locally inside the iPhone app sandbox (`PinLockData/`) and never touch any external PinLock server.
- Both Clash Mi (`PinLock-ClashMi.yaml`) and WireGuard (`PinLock.conf`) loop only `/32` traffic targeting the device's local Apple pairing tunnel (`10.7.0.1/32` or `198.19.0.1/32`), leaving normal internet traffic untouched.
- Diagnostic logs in **Settings → Advanced & Diagnostics** never log pairing keys, private keys, or credentials.

## Supported Versions

Only the latest tagged release on `main` receives security fixes and build updates.

## Reporting a Vulnerability

If you discover a security issue (such as credential exposure, unintended traffic routing, unsafe FFI memory handling in `rust-core`, or privilege/file handling issues in `pinlock-cli`):

- **Do not** post sensitive exploit details or personal pairing artifacts in public issues.
- Open a private **GitHub Security Advisory** via the repository's **Security → Advisories → Report a vulnerability** tab (if enabled), or open a minimal issue requesting a private channel without including sensitive payloads.
- Include steps to reproduce, affected version/commit, and potential impact so maintainers can respond quickly.
