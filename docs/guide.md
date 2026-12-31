# Install and use StegoGlyph

[Español](guide.es.md) · [Home](../README.md) · [Download 1.0.1](https://github.com/SrBernuy/StegoGlyph-AI/releases/tag/v1.0.1)

## Install

- **Windows x64** — Extract the [portable ZIP](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/StegoGlyph-1.0.1-Windows-x64.zip) and open `stegoglyph.exe` in the extracted folder. Keep the DLL files and the data folder together. This executable has no Authenticode signature. If Windows reports a missing Visual C++ runtime, use the [Microsoft x64 redistributable](https://aka.ms/vs/17/release/vc_redist.x64.exe).
- **Android 7 or later on ARM64** — Open the [signed APK](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/StegoGlyph-1.0.1-Android-arm64.apk) with Android's installer. A previous 14.1 test version used a different signing key. If you have it, first keep your PNGs in a separate folder. Android may require removing that test installation before installing this version.
- **iPhone with iOS 15 or later** — Use the [unsigned IPA](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/StegoGlyph-1.0.1-iOS-unsigned.ipa) with your own trusted signing and provisioning setup. The IPA requires signing before installation. It is a device build.

To verify a download on Windows, run `Get-FileHash -Algorithm SHA256 .\filename` with the actual filename. Compare the result with [SHA256SUMS.txt](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/SHA256SUMS.txt) before signing or installing.

## Encode

1. Open **Encode → Choose image**. On iOS you can select **Photo library** or **Files**.
2. Write an English message. The counter measures UTF-8 bytes after converting to lowercase and removing spaces. The range is 1–256 bytes. Repeated spaces and line breaks become single separators in the reading view.
3. Enter a password to encrypt the message. An empty field leaves it readable to anyone with a compatible reader.
4. Choose **Encode image**, then **Save PNG**. Keep the saved copy separate from the source. When sending, use the file attachment option to preserve the pixels.

## Decode

1. Open **Decode → Choose image** and select the received file. The original picture is unnecessary.
2. If the app detects a protected message, enter the password exactly as supplied. Tap **Decode image**.
3. Use **Copy message** for the formatted reading or expand **Literal text** to inspect the normalized characters. Suggested spacing can be wrong.

Try the [open example](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Open.png) and [protected example](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Protected.png) with demo password `demo`. Both read **Meet me by the lake at sunset.**

## Troubleshooting

| Symptom | Action |
| --- | --- |
| No readable V14 message | Try the saved PNG before it was edited or resized. Pictures made with V13.1 need their matching reader. |
| Verification failed | Check the password and try the original file. The app withholds unverified text. |
| Not enough memory | Close other apps and try again. When encoding you can choose a smaller source photo. |
| Unsupported photo | Choose a static PNG, JPEG or supported HEIC. Images must be between 1∶3 and 3∶1, at most 50 MP and 128 MiB. Available memory can lower the limit. |

Encoding produces a PNG with a short side of 1024 pixels. Starting with 1.0.1, **Decode** also accepts resized photos. It tries nearby dimensions and compensates for blur in memory, leaving your file untouched. If recovery fails, ask for the encoded PNG as a document or file. Compression can remove information needed to read the message. See [privacy and limitations](../SECURITY.md).
