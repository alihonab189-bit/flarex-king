#!/usr/bin/env bash
# Post-process Reelzo APK: strip native libs, repack, zipalign, re-sign.
set -euo pipefail
APK_DIR=/home/z/my-project/reelzo/build/app/outputs/flutter-apk
WORK=/tmp/apk_work
BT=/home/z/android-sdk/build-tools/36.0.0
KEYSTORE=/home/z/.android/debug.keystore

rm -rf "$WORK" && mkdir -p "$WORK"
cd "$WORK"
unzip -q "$APK_DIR/app-release.apk" -d extracted

# Strip native libraries (aarch64 GNU strip removes ELF debug symbols safely)
STRIP="env LD_LIBRARY_PATH=/tmp/binutils_dl/extracted/usr/lib/x86_64-linux-gnu /tmp/binutils_dl/extracted/usr/bin/aarch64-linux-gnu-strip"
for so in extracted/lib/arm64-v8a/*.so; do
  echo "Stripping $(basename $so): $(du -h $so | cut -f1) ->"
  $STRIP --strip-unneeded "$so"
  echo "  $(du -h $so | cut -f1)"
done

# Repack (store resources.arsc uncompressed per AAPT spec)
cd extracted
zip -q -r -X ../unsigned.apk . -x resources.arsc
zip -q -0 -X ../unsigned.apk resources.arsc
cd ..

# Align & sign
"$BT/zipalign" -f 4 unsigned.apk aligned.apk
"$BT/apksigner" sign --ks "$KEYSTORE" --ks-pass pass:android --out "$APK_DIR/Reelzo-v1.0.0-release.apk" aligned.apk
"$BT/apksigner" verify "$APK_DIR/Reelzo-v1.0.0-release.apk" && echo "SIGNATURE VERIFIED"
du -h "$APK_DIR/Reelzo-v1.0.0-release.apk"
