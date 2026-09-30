#!/usr/bin/env bash
# FLAREX v1.9.0 — strip native libs, repack (Stored .so), zipalign, sign.
set -euo pipefail
APK=/home/z/my-project/workdir/release_unstripped.apk
WORK=/home/z/my-project/workdir/apkfinal_v190
BT=/home/z/android-sdk/build-tools/36.0.0
DISPATCH=/home/z/my-project/scripts/llvm-strip-dispatch.sh
KEYSTORE=/home/z/my-project/reelzo/android/reelzo-release.keystore
OUT=/home/z/my-project/download/Flarex-v1.9.0-release.apk

rm -rf "$WORK" && mkdir -p "$WORK"
cd "$WORK"
echo "── extracting..."
unzip -q "$APK" -d extracted

echo "── stripping native libs (arm64 + arm32)..."
for so in extracted/lib/arm64-v8a/*.so extracted/lib/armeabi-v7a/*.so; do
  [ -f "$so" ] || continue
  before=$(du -h "$so" | cut -f1)
  "$DISPATCH" --strip-unneeded "$so" || { echo "strip failed for $so"; exit 1; }
  echo "  $(basename $so): $before -> $(du -h "$so" | cut -f1)"
done

# Drop any stray x86_64 lib if present
rm -rf extracted/lib/x86_64 2>/dev/null || true
# arm64-only build: libapp.so/libflutter.so ship arm64 exclusively; leaving
# armeabi-v7a plugin libs would let 32-bit devices install and then crash.
rm -rf extracted/lib/armeabi-v7a 2>/dev/null || true

echo "── repacking (resources.arsc + lib/*.so STORED)..."
cd extracted
zip -q -r -X ../packed.apk . -x resources.arsc -x "lib/*"
zip -q -0 -X ../packed.apk resources.arsc
# .so must be STORED (uncompressed) for extractNativeLibs=false
find lib -name "*.so" | while read -r so; do
  zip -q -0 -X ../packed.apk "$so"
done
cd ..

echo "── zipalign (-p: page-align stored .so)..."
"$BT/zipalign" -f -p 4 packed.apk aligned.apk

echo "── signing (v1+v2+v3)..."
"$BT/apksigner" sign \
  --ks "$KEYSTORE" --ks-key-alias reelzo \
  --ks-pass pass:reelzo123 --key-pass pass:reelzo123 \
  --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true \
  --out "$OUT" aligned.apk

echo "── verifying..."
"$BT/apksigner" verify --verbose "$OUT" | head -8
"$BT/aapt" dump badging "$OUT" | grep -E "^package|sdkVersion|native-code" | head -4
echo "── DONE: $OUT"
du -h "$OUT"
