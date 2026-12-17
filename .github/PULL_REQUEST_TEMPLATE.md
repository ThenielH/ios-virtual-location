## Summary
Describe what this PR changes and why.

## Checklist
- [ ] `cargo test` passes in `rust-core/` and `pinlock-cli/`
- [ ] iOS 17.0 minimum deployment target preserved (`#available(iOS 26, *)` guards on iOS 26+ APIs)
- [ ] No personal info, Apple Team IDs, certificates, or `.rppairing` / key files committed
- [ ] `README.md` updated (if user-facing behavior or UI changed)

## How Was It Tested?
- [ ] Unit tests (`cargo test`)
- [ ] iOS Simulator (`xcodebuild`)
- [ ] Real iPhone (state model & iOS version):
