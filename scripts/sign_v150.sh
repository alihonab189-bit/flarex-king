#!/bin/bash
# Reelzo v1.5.0 — repack (drop x86_64), zipalign, sign, verify
set -euo pipefail
SDK=/home/z/android-sdk
BT=$SDK/build-tools/36.0.0
PROJ=/home/z/my-project/reelzo
IN=$PROJ/build/app/outputs/flutter-apk/app-release.apk
WORK=/home/z/my-project/workdir/apkfinal
OUT=/home/z/my-project/download/Reelzo-v1.5.0-release.apk

mkdir -p "$WORK"
cd "$WORK"
rm -rf payload aligned
mkdir payload
cd payload
unzip -q "$IN"

# Drop stray x86_64 lib (only datastore counter sneaks in from a plugin)
if [ -d lib/x86_64 ]; then
  echo "removing lib/x86_64 ($(du -sh lib/x86_64 | cut -f1))"
  rm -rf lib/x86_64
fi

# Repack (deflate ok for non-.so; -X keeps no extra attrs)
zip -q -r -X -9 ../repacked.apk . -x '.*'
cd ..
"$BT/zipalign" -f -p 4 repacked.apk aligned.apk

"$BT/apksigner" sign \
  --ks "$PROJ/android/reelzo-release.keystore" \
  --ks-key-alias reelzo \
  --ks-pass pass:reelzo123 \
  --key-pass pass:reelzo123 \
  --v1-signing-enabled true \
  --v2-signing-enabled true \
  --v3-signing-enabled true \
  --out "$OUT" aligned.apk

echo "── VERIFY ──"
"$BT/apksigner" verify --verbose "$OUT" | head -6
"$BT/zipalign" -c -p 4 "$OUT" && echo "zipalign OK"
"$BT/aapt" dump badging "$OUT" | grep -E "^package|sdkVersion|targetSdkVersion|native-code"
ls -la "$OUT"
