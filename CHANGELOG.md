# Changelog

## 1.0.1 · Build 17

- Decode accepts resized photos and retries nearby dimensions to account for rounding by messaging apps. A second reading pass compensates for blur.
- Encode tests two reduced JPEG copies before selecting a PNG. This may take longer. The V14 format and password handling are unchanged.
- If recovery fails, the app asks for the original PNG. Recompression, cropping or other edits can still destroy the message.

## 1.0.0 · Build 16

First public release of StegoGlyph for Windows x64, Android ARM64 and iOS ARM64.

- Pulso interface with two actions, a reactive wave and support for reduced motion.
- Offline Rust engine shared by the three clients. Existing V14 photos remain readable.
- Optional message encryption, conditional password entry and a separate literal view.
- Memory-aware imports, automatic verification before saving and PNG export.
- Android builds use a dedicated release signing key. The 14.1 test APK has a different signature.

For older V13.1 photos, keep the matching reader. See [known limits](SECURITY.md).
