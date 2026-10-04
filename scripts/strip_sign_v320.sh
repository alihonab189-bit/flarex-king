#!/bin/bash
# v3.2.0 (build 25) — Everything-Real edition — strip + repack + zipalign + sign, Debian cross-binutils edition.
set -e
source /home/z/my-project/scripts/env.sh
cd /home/z/my-project/reelzo

export LD_LIBRARY_PATH=/home/z/my-project/workdir/binutils/rootfs/usr/lib/x86_64-linux-gnu:$LD_LIBRARY_PATH
STRIP_A64=/home/z/my-project/workdir/binutils/rootfs/usr/bin/aarch64-linux-gnu-strip
STRIP_AHF=/home/z/my-project/workdir/binutils/rootfs/usr/bin/arm-linux-gnueabihf-strip
SDK=/home/z/android-sdk
KS=android/reelzo-release.keystore
APK=build/app/outputs/flutter-apk/app-release.apk
OUT=/home/z/my-project/download
FINAL=FLAREX-KING-v3.2.0.apk

echo "=== 1) strip .so files (llvm-strip, all ABIs) ==="
rm -rf /home/z/my-project/workdir/rzstrip && mkdir -p /home/z/my-project/workdir/rzstrip && cd /home/z/my-project/workdir/rzstrip
unzip -o -q "/home/z/my-project/reelzo/$APK" "lib/*"
for f in $(find lib -name "*.so"); do
  case "$f" in
    *arm64-v8a*) "$STRIP_A64" --strip-all "$f" || echo "strip failed for $f (kept)" ;;
    *armeabi-v7a*) "$STRIP_AHF" --strip-all "$f" || echo "strip failed for $f (kept)" ;;
    *) echo "UNKNOWN ABI: $f — LEAVING UNTOUCHED" ;;
  esac
done
ls lib/

echo "=== 1b) drop leaked x86/x86_64 JNI libs (CameraX etc.) ==="
rm -rf lib/x86 lib/x86_64 lib/armeabi-v7a || true

echo "=== 2) repack (STORED) ==="
zip -q -d "/home/z/my-project/reelzo/$APK" "lib/*"
zip -q -0 -r "/home/z/my-project/reelzo/$APK" lib
cd /home/z/my-project/reelzo

echo "=== 3) zipalign ==="
"$SDK/build-tools/36.0.0/zipalign" -f -p 4 "$APK" "${APK%.apk}-aligned.apk"
mv "${APK%.apk}-aligned.apk" "$APK"

echo "=== 4) sign (v1-v4, no idsig file) ==="
rm -f "$OUT/$FINAL" "$OUT/$FINAL.idsig"
"$SDK/build-tools/36.0.0/apksigner" sign \
  --ks "$KS" --ks-key-alias reelzo \
  --ks-pass pass:reelzo123 --key-pass pass:reelzo123 \
  --v1-signing-enabled true --v2-signing-enabled true \
  --v3-signing-enabled true --v4-signing-enabled false \
  --out "$OUT/$FINAL" "$APK"

echo "=== 5) verify ==="
"$SDK/build-tools/36.0.0/apksigner" verify --print-certs "$OUT/$FINAL" | head -4
"$SDK/build-tools/36.0.0/zipalign" -c -p 4 "$OUT/$FINAL" && echo "ZIPALIGN OK"
"$SDK/build-tools/36.0.0/aapt" dump badging "$OUT/$FINAL" | rg "package:|application-label:'|native-code" | head -4
md5sum "$OUT/$FINAL"
ls -la "$OUT/$FINAL"
