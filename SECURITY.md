# Security and privacy

A screenshot app sees everything on your screen, so the rules are strict and checkable:

- **No network by default.** The only networking code is upload, which is off until you enter your own server or bucket. `tools/check-network.sh` enforces this in CI.
- **No analytics, crash reporting, accounts, or update pings.**
- **Screenshots stay in** `~/Library/Application Support/Karecik` and the folder you choose. You can turn the library off or clear it in Settings.
- **Upload secrets are kept in the Keychain.**
- **No third-party code.** Only Apple frameworks.
- **Redactions change pixels.** Exported blur and pixelation cannot be lifted off. The library keeps the original so you can edit later, so share exports, not library folders.

To report a vulnerability, use a private security advisory on GitHub.
