# Build StegoGlyph 1.0.1

The Flutter shell runs a single local Rust library. Encode writes a separate PNG and decodes that PNG in memory before offering it for export. Decode shows the normalized literal and a separate reading. A blank password explicitly selects the unencrypted format.

Choose a photo and type your message in Encode. Select **Encode image**, then **Save PNG**. In Decode, select the received image. The app reads the V14 frame before displaying a password field. The protection flag only controls the interface. Decode must still verify the message before displaying any text. Changing a photo clears the old password. The animated wave follows interaction events and respects the operating system's reduced motion preference.

## Windows x64

Use Flutter 3.50.4, Visual Studio with Desktop development with C++ and Rust 1.101.0. In the repository root run

```powershell
cargo test --locked --release --manifest-path core/Cargo.toml
cargo build --locked --release --manifest-path core/Cargo.toml
Set-Location app
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build windows --release
```

Keep the entire Release folder together. CMake installs the Rust DLL next to the executable.

## Mobile

The [manual build workflow](../.github/workflows/mobile.yml) pins Flutter and Rust. Both mobile jobs use [mobile.sh](../tools/mobile.sh). Check out the repository root and install the matching Rust target. The build downloads locked Flutter and Rust dependencies.

- On macOS with Xcode and the iOS SDK, install the aarch64-apple-ios target and run `bash tools/mobile.sh iOS`.
- On Linux x64 with Java 17 and Android SDK, NDK and build tools, install the aarch64-linux-android target and run `bash tools/mobile.sh Android`. Set ANDROID_HOME and ANDROID_NDK_HOME to the SDK and NDK directories.

The script places unsigned packages under `packages/`. Use your own identity for iOS provisioning or Android signing. The published Android APK is signed separately. Never commit signing material.

## Reproduce the integration tests

After a Windows build, run these commands from the app directory. Download the [original landscape without a message](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Original.png) to your temporary directory first. The negative control needs the unencoded image.

```powershell
$lib = (Resolve-Path ../core/target/release/stegoglyph.dll).Path
$photo = (Resolve-Path "$env:TEMP/StegoGlyph-1.0.0-Original.png").Path
$frames = (New-Item -ItemType Directory -Force "$env:TEMP/StegoGlyph-frames").FullName
flutter test --no-pub --dart-define="SG_LIBRARY=$lib" --dart-define="SG_PHOTO=$photo" --dart-define="SG_SHOTS=$frames"
```

## Limits

The V14 wire format is unchanged. Use V13.1 for earlier pictures. Input is a static PNG, JPEG or supported HEIC up to 50 MP and 3:1. The output short side is 1024 px. Prefer sending the PNG as a file. Resizing, cropping or transcoding can prevent recovery.

Import applies an absolute 128 MiB file limit and a smaller dynamic threshold. The app allows one fifth of the import budget for the file. The budget is 60% of estimated available memory, capped at 1536 MiB, with a 320 MiB fallback when the estimate is unavailable. The decoder also checks pixel dimensions and estimated workspace. Memory pressure may change during an operation. Flutter streams the picker source into one native input buffer. Rust returns a lossless working PNG. Decode first checks native V14 images at their original size. For resized inputs, it tries up to five nearby aspect-preserving dimensions. The password step reuses the matched raster. The source file stays untouched.

English messages contain 1–256 UTF-8 bytes after lowercasing and whitespace removal. The sender records corrections to the shared word model when needed. A single space represents a whitespace run. If the sender typed no spaces, suggested breaks are labeled and can be wrong. The app does not guess the content of a failed authentication.

The language counts originate from the English side of Tatoeba via [ManyThings](https://www.manythings.org/anki/) (CC BY 2.0 France, Tatoeba contributors). The client includes derived counts and trained weights, not the training photographs or raw sentence corpus. See [attribution](../NOTICE.md) and [license](../LICENSE.md).
