#!/usr/bin/env bash
# FLAREX toolchain restore v5 — setsid-safe, resumable downloads, idempotent
set -uo pipefail
W=/home/z/my-project/workdir
SDK=/home/z/android-sdk
FLUTTER_ROOT=/home/z/flutter
JDK=/home/z/jdk
mkdir -p "$W" "$SDK"
log(){ echo "[$(date +%H:%M:%S)] $*"; }

fetch(){ # fetch <url> <out> — resumable with retries
  local url="$1" out="$2" n=0
  while [ $n -lt 8 ]; do
    curl -sL --retry 5 --retry-delay 3 -C - --connect-timeout 30 --speed-time 60 --speed-limit 10000 "$url" -o "$out" && {
      [ -s "$out" ] && return 0;
    }
    n=$((n+1)); log "retry $n for $url"; sleep 4
  done
  return 1
}

if [ ! -x "$JDK/bin/java" ]; then
  log "=== JDK 21 ==="
  fetch "https://api.adoptium.net/v3/binary/latest/21/ga/linux/x64/jdk/hotspot/normal/eclipse" "$W/jdk.tar.gz"
  mkdir -p "$JDK"
  tar xf "$W/jdk.tar.gz" -C "$JDK" --strip-components=1 && rm -f "$W/jdk.tar.gz"
fi
"$JDK/bin/java" -version 2>&1 | head -1
log "=== JDK done ==="

if [ ! -x "$FLUTTER_ROOT/bin/flutter" ]; then
  log "=== Flutter SDK ==="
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
  fetch "$FLUTTER_URL" "$W/flutter.tar.xz"
  log "Downloaded $(du -h "$W/flutter.tar.xz" | cut -f1), extracting..."
  tar xf "$W/flutter.tar.xz" -C /home/z/
  rm -f "$W/flutter.tar.xz"
fi
git config --global --add safe.directory "$FLUTTER_ROOT"
export PATH="$FLUTTER_ROOT/bin:$PATH"
export JAVA_HOME="$JDK"
flutter config --no-analytics --jdk-dir "$JDK" >/dev/null 2>&1
log "=== Flutter done ==="

if [ ! -d "$SDK/cmdline-tools/latest" ]; then
  log "=== Android cmdline-tools ==="
  cd "$W"
  fetch "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip" "$W/cmdtools.zip"
  mkdir -p "$SDK/cmdline-tools"
  unzip -q -o "$W/cmdtools.zip" -d "$SDK/cmdline-tools"
  [ -d "$SDK/cmdline-tools/cmdline-tools" ] && mv "$SDK/cmdline-tools/cmdline-tools" "$SDK/cmdline-tools/latest"
  rm -f "$W/cmdtools.zip"
fi
export PATH="$SDK/cmdline-tools/latest/bin:$PATH"
yes | sdkmanager --licenses > /dev/null 2>&1 || true
log "=== SDK packages ==="
if [ ! -d "$SDK/platforms/android-36" ]; then
  fetch "https://dl.google.com/android/repository/platform-36_r02.zip" "$W/p36.zip" && {
    mkdir -p "$SDK/platforms/android-36"
    unzip -q -o "$W/p36.zip" -d "$W/p36x"
    [ -d "$W/p36x/android-36" ] && cp -r "$W/p36x/android-36/." "$SDK/platforms/android-36/" || cp -r "$W/p36x/." "$SDK/platforms/android-36/"
    rm -rf "$W/p36.zip" "$W/p36x"
  }
fi
if [ ! -d "$SDK/build-tools/36.0.0" ]; then
  fetch "https://dl.google.com/android/repository/build-tools_r36-linux.zip" "$W/bt36.zip" && {
    mkdir -p "$SDK/build-tools/36.0.0"
    unzip -q -o "$W/bt36.zip" -d "$W/bt36x"
    D=$(ls "$W/bt36x" | head -1); cp -r "$W/bt36x/$D/." "$SDK/build-tools/36.0.0/"
    rm -rf "$W/bt36.zip" "$W/bt36x"
  }
fi
if [ ! -d "$SDK/platform-tools/adb" ] && [ ! -x "$SDK/platform-tools/adb" ]; then
  fetch "https://dl.google.com/android/repository/platform-tools_r35.0.2-linux.zip" "$W/pt.zip" && {
    unzip -q -o "$W/pt.zip" -d "$SDK/"; rm -f "$W/pt.zip"
  }
fi
log "=== ALL STEPS COMPLETE ==="
