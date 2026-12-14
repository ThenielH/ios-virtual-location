# Changelog

## v1.0.4

### Highlights
- **True iOS 17–25 & macOS 12+ Compatibility:** Pinned `IPHONEOS_DEPLOYMENT_TARGET=17.0` and `MACOSX_DEPLOYMENT_TARGET=12.0` when compiling Rust crypto/network objects so `PinLock.ipa` links cleanly for iOS 17+ and `PinLock-Setup-macOS.dmg` targets macOS 12+.
- **Clean Zero-Warning Builds:** Added `UIRequiresFullScreen` to `Info.plist`, specified `-destination 'generic/platform=iOS'` for `xcodebuild`, removed unused Rust imports in `pinlock-cli`, and upgraded GitHub Actions to Node 24 workflows.

## v1.0.3

### Highlights
- **In-App Disclaimers & Reminders:** Added a compact **"Good to Know"** launch pop-up covering key PinLock reminders (keeping PinLock & WireGuard alive, no instant "jump" protection, GPS vs. IP VPN difference, stationary motion sensors, indoor `Real GPS` recovery, and Screen Time/MDM limits).
- **Flexible Dismissal:** Tap **Got It** to dismiss until the next full app restart, or **Don't Show Again** to hide launch pop-ups permanently (re-enable anytime in Settings).
- **Detailed Disclaimers & Live Reminder Strip:** Added expandable, detailed explanations and a launch-toggle under **Settings → Important Disclaimers & Reminders**, plus a subtle reminder strip while your location is locked.
- **README Disclaimers & Changelog Support:** Documented common misconceptions on GitHub and added curated release notes for every tagged release.

## v1.0.2

### Highlights
- **Universal macOS Installer:** Added **`PinLock-Setup-macOS.dmg`** (Apple Silicon + Intel) with automatic Terminal launch on double-click and backup pairing saved cleanly to `~/Downloads`.
- **README Quick Jump Links:** Added a top navigation bar linking straight to Privacy & Safety, Setup, Everyday Usage, Turn Off, Uninstall, and Troubleshooting.
- **Setup Flexibility Clarifications:** Clarified that a burner Apple ID, iLoader, Apple Devices (if USB drivers already exist), and pre-downloading offline support are optional choices rather than strict requirements.

## v1.0.1

### Highlights
- **Clean Worldwide GPS Reset:** Fixed GPS reset behavior to clear simulation cleanly without injecting stale cached coordinates, working uniformly anywhere on Earth and avoiding idle `Force Reset GPS` side effects.
- **Indoor Recovery Diagnostics:** Filtered post-reset location samples and added an indoor recovery prompt with a **Refresh** action when accuracy falls back above 100 m.
- **UI Hang & Responsiveness Fixes:** Moved `AVAudioSession` / `AVAudioEngine` keep-alive work off the main thread, eliminated blocking FFI calls when toggling tunnel settings, and fixed WireGuard reconnect detection on new ephemeral ports.
