#!/usr/bin/env bash
# Reelzo build environment setup: Flutter SDK + Android SDK (background task)
set -uo pipefail
W=/home/z/my-project/workdir
SDK=/home/z/android-sdk
FLUTTER_ROOT=/home/z/flutter
mkdir -p "$W" "$SDK"
log(){ echo "[$(date +%H:%M:%S)] $*"; }

log "=== STEP 1: Flutter SDK ==="
cd "$W"
curl -s https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json -o releases.json
FLUTTER_URL=$(python3 -c "
import json
d=json.load(open('$W/releases.json'))
h=d['current_release']['stable']
for r in d['releases']:
    if r['hash']==h and r.get('dart_sdk_arch','x64')=='x64':
        print(d['base_url']+'/'+r['archive']); break
")
log "Flutter archive: $FLUTTER_URL"
curl -sL "$FLUTTER_URL" -o flutter.tar.xz
log "Downloaded $(du -h flutter.tar.xz | cut -f1), extracting..."
tar xf flutter.tar.xz -C /home/z/
rm -f flutter.tar.xz
git config --global --add safe.directory "$FLUTTER_ROOT"
export PATH="$FLUTTER_ROOT/bin:$PATH"
flutter config --no-analytics >/dev/null 2>&1
log "Precaching android artifacts only (saves disk)..."
flutter precache --android >/dev/null 2>&1
flutter --version || log "!!! flutter --version FAILED"
log "=== Flutter done ==="

# Fonts (Inter variable font, offline-safe typography)
curl -sL "https://github.com/google/fonts/raw/main/ofl/inter/Inter%5Bopsz%2Cwght%5D.ttf" -o "$W/Inter.ttf" || true
sz=$(stat -c%s "$W/Inter.ttf" 2>/dev/null || echo 0)
log "Inter font size: $sz bytes"
if [ "$sz" -lt 100000 ]; then rm -f "$W/Inter.ttf"; log "Inter download failed, will use system fonts"; fi

log "=== STEP 2: Android cmdline-tools ==="
cd "$W"
curl -sL https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip -o cmdtools.zip
mkdir -p "$SDK/cmdline-tools"
unzip -q cmdtools.zip -d "$SDK/cmdline-tools"
mv "$SDK/cmdline-tools/cmdline-tools" "$SDK/cmdline-tools/latest"
rm -f cmdtools.zip
export ANDROID_HOME="$SDK"
export PATH="$SDK/cmdline-tools/latest/bin:$PATH"
touch "$SDK/repositories.cfg"
log "Accepting licenses..."
yes | sdkmanager --licenses >/dev/null 2>&1
log "Installing platform-tools, platforms 34/35/36, build-tools 34/35..."
yes | sdkmanager --install "platform-tools" "platforms;android-34" "platforms;android-35" "platforms;android-36" "build-tools;34.0.0" "build-tools;35.0.0" > "$W/sdk_install.log" 2>&1
log "=== SDK packages done ==="

log "=== ENV SUMMARY ==="
flutter --version 2>/dev/null | head -2
sdkmanager --list_installed 2>/dev/null | head -20
df -h / | tail -1
log "=== SETUP COMPLETE ==="
