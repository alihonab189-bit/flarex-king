#!/bin/bash
# v4.7.1 — strip + repack + zipalign + sign (arm64-v8a ONLY build)
# Cert MUST stay identical to v4.4.0 (SHA-256 95413b3e…) so the Play-style
# in-place update preserves every user's vault, session and content.
set -e
source /home/z/my-project/scripts/env.sh
cd /home/z/my-project/reelzo

export LD_LIBRARY_PATH=/home/z/my-project/workdir/binutils/usr/lib/x86_64-linux-gnu:$LD_LIBRARY_PATH
STRIP_A64=/home/z/my-project/workdir/binutils/usr/bin/aarch64-linux-gnu-strip
SDK=/home/z/android-sdk
KS=android/reelzo-release.keystore
APK=build/app/outputs/flutter-apk/app-release.apk
OUT=/home/z/my-project/download
FINAL=FLAREX-KING-v4.7.2.apk

echo "=== 1) strip .so files (arm64 only) ==="
rm -rf /home/z/my-project/workdir/rzstrip && mkdir -p /home/z/my-project/workdir/rzstrip
cd /home/z/my-project/workdir/rzstrip
unzip -o -q "/home/z/my-project/reelzo/$APK" "lib/*"
echo "--- lib ABIs present:"; ls lib/ || true
echo "--- stub inventory (dropped below):"
for f in $(find lib -name "*.so"); do
  case "$f" in
    *arm64-v8a*) "$STRIP_A64" --strip-all "$f" || echo "strip failed for $f (kept)" ;;
    *) echo "  STUB/OTHER ABI: $f"; rm -f "$f" ;;
  esac
done
# Drop empty directories left behind by removed ABIs
find lib -type d -empty -delete || true
ls lib/ || true

echo "=== 2) repack (STORED) ==="
cd /home/z/my-project/workdir/rzstrip
zip -q -d "/home/z/my-project/reelzo/$APK" "lib/*" || true
zip -q -0 -r "/home/z/my-project/reelzo/$APK" lib
cd /home/z/my-project/reelzo

echo "=== 3) zipalign ==="
"$SDK/build-tools/36.0.0/zipalign" -f -p 4 "$APK" "${APK%.apk}-aligned.apk"
mv "${APK%.apk}-aligned.apk" "$APK"

echo "=== 4) sign (v1+v2+v3+v4, reelzo cert) ==="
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
"$SDK/build-tools/36.0.0/aapt" dump badging "$OUT/$FINAL" | grep -E "package:|native-code|application-label|sdkVersion" | head -5
ls -la "$OUT/$FINAL"*
