#!/bin/bash
# FLAREX v2.0.0 build → strip → repack → zipalign → sign → verify
set -e
source /home/z/my-project/scripts/env.sh
cd /home/z/my-project/reelzo

STRIP=/home/z/my-project/workdir/binutils/rootfs/usr/bin/aarch64-linux-gnu-strip
SDK=/home/z/android-sdk
KS=android/reelzo-release.keystore
APK=build/app/outputs/flutter-apk/app-release.apk
OUT=/home/z/my-project/download

echo "=== 1) gradle stop ==="
./android/gradlew --stop >/dev/null 2>&1 || true
pkill -f GradleDaemon || true
sleep 2

echo "=== 2) flutter build (arm64) ==="
/home/z/flutter/bin/flutter build apk --release --target-platform android-arm64

echo "=== 3) inspect APK contents ==="
unzip -l "$APK" | grep -E "lib/|\.so" | head -10
du -h "$APK"

echo "=== 4) strip .so files ==="
mkdir -p /tmp/rzstrip && rm -rf /tmp/rzstrip/* && cd /tmp/rzstrip
unzip -o -q "/home/z/my-project/reelzo/$APK" "lib/*" "resources.arsc" 2>/dev/null || true
find lib -name "*.so" -exec ls -la {} \;
for f in $(find lib -name "*.so"); do
  "$STRIP" --strip-all "$f" || echo "strip failed for $f (kept)"
done
find lib -name "*.so" -exec ls -la {} \;

echo "=== 5) repack: replace stripped libs (STORED compression) ==="
cd /tmp/rzstrip
zip -q -d "/home/z/my-project/reelzo/$APK" "lib/*" || true
zip -q -0 -r "/home/z/my-project/reelzo/$APK" lib
# ensure resources.arsc stays STORED (already is; only re-add if we extracted it)
cd /home/z/my-project/reelzo

echo "=== 6) zipalign ==="
"$SDK/build-tools/36.0.0/zipalign" -f -p 4 "$APK" "${APK%.apk}-aligned.apk"
mv "${APK%.apk}-aligned.apk" "$APK"

echo "=== 7) sign (v1+v2+v3+v4) ==="
"$SDK/build-tools/36.0.0/apksigner" sign \
  --ks "$KS" --ks-key-alias reelzo \
  --ks-pass pass:reelzo123 --key-pass pass:reelzo123 \
  --v1-signing-enabled true --v2-signing-enabled true \
  --v3-signing-enabled true --v4-signing-enabled true \
  --out "$OUT/Flarex-v2.0.0-release.apk" "$APK"

echo "=== 8) verify ==="
"$SDK/build-tools/36.0.0/apksigner" verify --print-certs "$OUT/Flarex-v2.0.0-release.apk" | head -6
"$SDK/build-tools/36.0.0/aapt" dump badging "$OUT/Flarex-v2.0.0-release.apk" | grep -E "^package|native-code|application-label" | head -4
du -h "$OUT/Flarex-v2.0.0-release.apk"
echo "PIPELINE DONE"
