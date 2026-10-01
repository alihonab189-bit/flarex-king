#!/bin/bash
# v2.8.0 — strip + repack + zipalign + sign (dual-ABI arm+arm64 build)
# Bakes in the CameraX x86/x86_64 JNI leak removal that v2.5.0 did manually.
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
FINAL=Flarex-v2.8.0-release.apk

echo "=== 1) strip .so files (dispatch by ABI) ==="
rm -rf /home/z/my-project/workdir/rzstrip && mkdir -p /home/z/my-project/workdir/rzstrip && cd /home/z/my-project/workdir/rzstrip
unzip -o -q "/home/z/my-project/reelzo/$APK" "lib/*"
for f in $(find lib -name "*.so"); do
  case "$f" in
    *arm64-v8a*) "$STRIP_A64" --strip-all "$f" || echo "strip failed for $f (kept)" ;;
    *armeabi-v7a*) "$STRIP_AHF" --strip-all "$f" || echo "strip failed for $f (kept)" ;;
    *) echo "UNKNOWN ABI: $f — LEAVING UNTOUCHED" ;;
  esac
done

echo "=== 1b) drop leaked x86/x86_64 JNI libs (CameraX etc.) ==="
rm -rf lib/x86 lib/x86_64 || true
find lib -name "*.so" | while read -r f; do
  if "$STRIP_A64" -e "$f" >/dev/null 2>&1; then :; fi
done
ls lib/ || true

echo "=== 2) repack (STORED) ==="
zip -q -d "/home/z/my-project/reelzo/$APK" "lib/*"
zip -q -0 -r "/home/z/my-project/reelzo/$APK" lib
cd /home/z/my-project/reelzo

echo "=== 3) zipalign ==="
"$SDK/build-tools/36.0.0/zipalign" -f -p 4 "$APK" "${APK%.apk}-aligned.apk"
mv "${APK%.apk}-aligned.apk" "$APK"

echo "=== 4) sign ==="
rm -f "$OUT/$FINAL" "$OUT/$FINAL.idsig"
"$SDK/build-tools/36.0.0/apksigner" sign \
  --ks "$KS" --ks-key-alias reelzo \
  --ks-pass pass:reelzo123 --key-pass pass:reelzo123 \
  --v1-signing-enabled true --v2-signing-enabled true \
  --v3-signing-enabled true --v4-signing-enabled true \
  --out "$OUT/$FINAL" "$APK"

echo "=== 5) verify ==="
"$SDK/build-tools/36.0.0/apksigner" verify --print-certs "$OUT/$FINAL" | head -6
"$SDK/build-tools/36.0.0/zipalign" -c -p 4 "$OUT/$FINAL" && echo "ZIPALIGN OK"
"$SDK/build-tools/36.0.0/aapt" dump badging "$OUT/$FINAL" | rg "package:|native-code|application-label|sdkVersion" | head -5
ls -la "$OUT/$FINAL"*
