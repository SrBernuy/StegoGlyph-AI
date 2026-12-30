# Changelog

## 1.0.0 · Build 16

First public release of StegoGlyph for Windows x64, Android ARM64 and iOS ARM64.

- Pulso interface with two actions, a reactive wave and support for reduced motion.
- Offline Rust engine shared by the three clients. Existing V14 photos remain readable.
- Optional message encryption, conditional password entry and a separate literal view.
- Memory-aware imports, automatic verification before saving and PNG export.
- Android builds use a dedicated release signing key. The 14.1 test APK has a different signature.

For older V13.1 photos, keep the matching reader. See [known limits](SECURITY.md).
