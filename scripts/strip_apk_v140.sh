#!/usr/bin/env bash
# Reelzo v1.4.0 post-build: strip native libs in-place, zipalign, sign, verify.
set -euo pipefail
APK=/home/z/my-project/reelzo/build/app/outputs/flutter-apk/app-release.apk
WORK=/tmp/apk_work
BT=/home/z/android-sdk/build-tools/36.0.0
KS=/home/z/my-project/reelzo/android/reelzo-release.keystore
OUT=/home/z/my-project/download/Reelzo-v1.4.0-release.apk

rm -rf "$WORK" && mkdir -p "$WORK/extracted"
cd "$WORK"

echo "== extracting lib/ =="
unzip -q "$APK" 'lib/*' -d extracted
du -sh extracted/lib/*/

echo "== stripping =="
BIN=/tmp/binutils_dl/extracted/usr/bin
LIB=/tmp/binutils_dl/extracted/usr/lib/x86_64-linux-gnu
AA="$BIN/aarch64-linux-gnu-strip"
ARM="$BIN/arm-linux-gnueabihf-strip"
for so in extracted/lib/arm64-v8a/*.so; do
  before=$(du -h "$so" | cut -f1)
  env LD_LIBRARY_PATH=$LIB "$AA" --strip-unneeded "$so"
  echo "  $(basename $so): $before -> $(du -h $so | cut -f1)"
done
for so in extracted/lib/armeabi-v7a/*.so; do
  before=$(du -h "$so" | cut -f1)
  env LD_LIBRARY_PATH=$LIB "$ARM" --strip-unneeded "$so"
  echo "  $(basename $so): $before -> $(du -h $so | cut -f1)"
done

echo "== repacking libs into APK =="
# x86_64 stray lib (12K datastore counter) not in target ABIs — remove.
zip -q -d "$APK" 'lib/x86_64/*' || true
# .so MUST be STORED (manifest extractNativeLibs=false) + page-aligned by zipalign.
cd extracted
zip -q -0 -X "$APK" lib/arm64-v8a/*.so lib/armeabi-v7a/*.so
cd ..

echo "== zipalign =="
"$BT/zipalign" -f -p 4 "$APK" aligned.apk

echo "== signing =="
"$BT/apksigner" sign \
  --ks "$KS" --ks-key-alias reelzo \
  --ks-pass pass:reelzo123 --key-pass pass:reelzo123 \
  --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true \
  --out "$OUT" aligned.apk

echo "== verify =="
"$BT/apksigner" verify --verbose "$OUT" | head -6
"$BT/zipalign" -c -p 4 "$OUT" && echo "ALIGNMENT OK"
du -h "$OUT"
