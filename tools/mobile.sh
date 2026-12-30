#!/usr/bin/env bash
# Run from the repository root with the Flutter SDK and Rust target installed.
set -euo pipefail
export CI=true FLUTTER_SUPPRESS_ANALYTICS=true
mkdir -p packages
(cd app && flutter pub get --enforce-lockfile)
case "$1" in
  iOS)
    export IPHONEOS_DEPLOYMENT_TARGET=15.0
    cargo build --locked --release --manifest-path core/Cargo.toml --target aarch64-apple-ios
    mkdir -p app/ios/Native
    cp core/target/aarch64-apple-ios/release/libstegoglyph.a app/ios/Native/
    (cd app && flutter build ios --release --no-codesign --no-pub)
    product=app/build/ios/iphoneos/Runner.app
    nm -gU "$product/Runner" > ios-exports.txt
    grep ' _sg_process$' ios-exports.txt
    grep ' _sg_release$' ios-exports.txt
    plutil -lint "$product/Info.plist"
    mkdir -p staging/Payload
    ditto "$product" staging/Payload/Runner.app
    (cd staging && ditto -c -k --norsrc --keepParent Payload ../packages/StegoGlyph-1.0.0-unsigned.ipa)
    ;;
  Android)
    ndk="${ANDROID_NDK_HOME:-${ANDROID_NDK:-}}"
    if [ -z "$ndk" ]; then ndk=$(ls -d "$ANDROID_HOME"/ndk/* | sort -V | tail -1); fi
    export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android24-clang"
    export CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS="-Clink-arg=-Wl,-z,max-page-size=16384"
    cargo build --locked --release --manifest-path core/Cargo.toml --target aarch64-linux-android
    dst=app/android/app/src/main/jniLibs/arm64-v8a
    mkdir -p "$dst"
    cp core/target/aarch64-linux-android/release/libstegoglyph.so "$dst/"
    (cd app && flutter build apk --release --target-platform android-arm64 --no-pub)
    apk=packages/StegoGlyph-1.0.0-arm64-unsigned.apk
    src=app/build/app/outputs/flutter-apk/app-release.apk
    if [ ! -f "$src" ]; then src=app/build/app/outputs/apk/release/app-release-unsigned.apk; fi
    cp "$src" "$apk"
    unzip -tq "$apk" lib/arm64-v8a/libstegoglyph.so
    bt=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
    "$bt/zipalign" -c -P 16 4 "$apk"
    "$bt/aapt" dump permissions "$apk" > permissions.txt
    cat permissions.txt
    if grep -F 'android.permission.INTERNET' permissions.txt; then exit 1; fi
    ;;
  *) exit 2 ;;
esac
