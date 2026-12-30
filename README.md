<p align="center"><img src="docs/media/cover.png" width="100%" alt="StegoGlyph · Windows / Android / iOS"></p>

<p align="center"><a href="README.md">English</a> · <a href="README.es.md">Español</a> &nbsp; | &nbsp; <a href="docs/guide.md">User guide</a> · <a href="https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Demo.mp4">Watch the demo</a> · <a href="https://github.com/SrBernuy/StegoGlyph-AI/releases/tag/v1.0.0">v1.0.0</a></p>

# StegoGlyph AI

StegoGlyph writes a short message into a photo and reads it back on another device. Two small neural networks help the app choose where to write and recover the message. Processing runs locally. Password protection is optional.

## Download

| Platform | Download | Installation |
| --- | --- | --- |
| Windows x64 | [ZIP](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Windows-x64.zip) | Extract the whole folder and launch `stegoglyph.exe`. |
| Android ARM64 | [APK](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Android-arm64.apk) | Signed APK for manual installation. |
| iOS 15+ | [IPA](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-iOS-unsigned.ipa) | Sign the device build before installing. |

[SHA-256 checksums](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/SHA256SUMS.txt) · [Build from source](app/README.md)

## Try it in a minute

1. Download one of the two examples. [Open PNG](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Open.png) · [Protected PNG](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Protected.png)
2. Open **Decode**, tap **Choose image** and select the PNG. Only the second example asks for the demo password `demo`.
3. Tap **Decode image**. Both files should display **Meet me by the lake at sunset.**

<p align="center"><img src="docs/media/demo.gif" width="266" alt="Encoding and reading a password-protected photo in StegoGlyph"></p>

To make your own, select a photo in **Encode**, enter a message and tap **Encode image**. The app reads back the result before offering **Save PNG**.

## What survives the round trip

The V14 format accepts up to 256 UTF-8 bytes after lowercasing and removing whitespace. Word spacing is optimized for English. **Literal text** shows the normalized characters. The app labels suggested word breaks separately.

Without a password the message is unencrypted. The presence of a message can be detected. Editing the picture may prevent recovery. Read the [privacy notes, limitations and reporting instructions](SECURITY.md).

## Project

The [Flutter client](app/) uses the [Rust engine](core/) and [bundled models](core/resources/). You can build the app without downloading training photos. See the [changelog](CHANGELOG.md) and [third-party notices](NOTICE.md).

Original code is available under [PolyForm Noncommercial 1.0.0](LICENSE.md).
