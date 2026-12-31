<p align="center"><img src="docs/media/cover.png" width="100%" alt="StegoGlyph · Windows / Android / iOS"></p>

<p align="center"><a href="README.md">English</a> · <a href="README.es.md">Español</a> &nbsp; | &nbsp; <a href="docs/guide.md">User guide</a> · <a href="https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Demo.mp4">Watch the demo</a> · <a href="https://github.com/SrBernuy/StegoGlyph-AI/releases/tag/v1.0.1">v1.0.1</a></p>

# StegoGlyph AI

**StegoGlyph is an AI-powered image steganography app.** Hide a short message in a photo and read it on another device. Two neural networks help adapt the changes to each photo’s texture and recover the message. All processing happens on your device.

## Download

| Platform | Download | Installation |
| --- | --- | --- |
| Windows x64 | [ZIP](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/StegoGlyph-1.0.1-Windows-x64.zip) | Extract the whole folder and launch `stegoglyph.exe`. |
| Android ARM64 | [APK](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/StegoGlyph-1.0.1-Android-arm64.apk) | Signed APK for manual installation. |
| iOS 15+ | [IPA](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/StegoGlyph-1.0.1-iOS-unsigned.ipa) | Sign the device build before installing. |

[SHA-256 checksums](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/SHA256SUMS.txt) · [Build from source](app/README.md)

## Try it in a minute

1. Download one of the two examples. [Open PNG](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Open.png) · [Protected PNG](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Protected.png)
2. Open **Decode**, tap **Choose image** and select the PNG. Only the second example asks for the demo password `demo`.
3. Tap **Decode image**. Both files should display **Meet me by the lake at sunset.**

<p align="center"><img src="docs/media/demo.gif" width="266" alt="Encoding and reading a password-protected photo in StegoGlyph"></p>

To make your own, select a photo in **Encode**, enter a message and tap **Encode image**. The app reads back the result before offering **Save PNG**.

## How StegoGlyph works

Basic LSB substitution stores one message bit in the least significant position of a single color channel. StegoGlyph represents each bit through a combined brightness measurement across multiple pixels. In a picture of a lake, the encoder can use more of the texture in the trees and leave a smooth sky largely alone.

The [planner](core/src/models.rs) combines a small neural network with local contrast and color measurements. The [encoder](core/src/detail.rs) tests candidate images at several JPEG quality settings before saving a PNG. A second network helps read the bits, and error correction can repair some damage. Decode now retries resized photos automatically. For the best chance of recovery, send the PNG as a file. Resizing or recompression can still prevent recovery.

## Who can read the message?

**Without a password, anyone with the encoded image and a compatible reader can recover the text.** They do not need the original photo. The checksum helps detect accidental damage. A password enables [authenticated encryption of the message](core/src/packet.rs). In either mode, a statistical analysis may reveal signs of embedding. Detecting those signs is a separate task from reading the text.

## What survives the round trip

The V14 format accepts up to 256 UTF-8 bytes after lowercasing and removing whitespace. Word spacing is optimized for English. **Literal text** shows the normalized characters. The app labels suggested word breaks separately.

Read the [privacy notes, limitations and reporting instructions](SECURITY.md).

## Project

The [Flutter client](app/) uses the [Rust engine](core/) and [bundled models](core/resources/). You can build the app without downloading training photos. See the [changelog](CHANGELOG.md) and [third-party notices](NOTICE.md).

Original code is available under [PolyForm Noncommercial 1.0.0](LICENSE.md).
