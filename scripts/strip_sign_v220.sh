#!/bin/bash
# Strip + repack + zipalign + sign (reuses the existing release build)
set -e
source /home/z/my-project/scripts/env.sh
cd /home/z/my-project/reelzo

export LD_LIBRARY_PATH=/home/z/my-project/workdir/binutils/rootfs/usr/lib/x86_64-linux-gnu:$LD_LIBRARY_PATH
STRIP=/home/z/my-project/workdir/binutils/rootfs/usr/bin/aarch64-linux-gnu-strip
SDK=/home/z/android-sdk
KS=android/reelzo-release.keystore
APK=build/app/outputs/flutter-apk/app-release.apk
OUT=/home/z/my-project/download

echo "=== 1) strip .so files ==="
rm -rf /tmp/rzstrip && mkdir -p /tmp/rzstrip && cd /tmp/rzstrip
unzip -o -q "/home/z/my-project/reelzo/$APK" "lib/*"
for f in $(find lib -name "*.so"); do
  "$STRIP" --strip-all "$f" || echo "strip failed for $f (kept)"
done
ls -la lib/arm64-v8a/

echo "=== 2) repack (STORED) ==="
zip -q -d "/home/z/my-project/reelzo/$APK" "lib/*"
zip -q -0 -r "/home/z/my-project/reelzo/$APK" lib
cd /home/z/my-project/reelzo

echo "=== 3) zipalign ==="
"$SDK/build-tools/36.0.0/zipalign" -f -p 4 "$APK" "${APK%.apk}-aligned.apk"
mv "${APK%.apk}-aligned.apk" "$APK"

echo "=== 4) sign ==="
rm -f "$OUT/Flarex-v2.2.0-release.apk" "$OUT/Flarex-v2.2.0-release.apk.idsig"
"$SDK/build-tools/36.0.0/apksigner" sign \
  --ks "$KS" --ks-key-alias reelzo \
  --ks-pass pass:reelzo123 --key-pass pass:reelzo123 \
  --v1-signing-enabled true --v2-signing-enabled true \
  --v3-signing-enabled true --v4-signing-enabled true \
  --out "$OUT/Flarex-v2.2.0-release.apk" "$APK"

echo "=== 5) verify ==="
"$SDK/build-tools/36.0.0/apksigner" verify --print-certs "$OUT/Flarex-v2.2.0-release.apk" | head -3
"$SDK/build-tools/36.0.0/zipalign" -c 4 "$OUT/Flarex-v2.2.0-release.apk" && echo ZIPALIGN_OK
"$SDK/build-tools/36.0.0/aapt" dump badging "$OUT/Flarex-v2.2.0-release.apk" | grep -E "^package|native-code" | head -2
du -h "$OUT/Flarex-v2.2.0-release.apk"
echo "STRIP+SIGN DONE"
