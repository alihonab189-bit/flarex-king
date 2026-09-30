#!/usr/bin/env bash
# Reelzo toolchain restore v2 — Flutter + JDK21 + Android SDK (build-tools 36)
set -uo pipefail
W=/home/z/my-project/workdir
SDK=/home/z/android-sdk
FLUTTER_ROOT=/home/z/flutter
JDK=/home/z/jdk
mkdir -p "$W" "$SDK"
log(){ echo "[$(date +%H:%M:%S)] $*"; }

log "=== STEP 1: JDK 21 (Temurin) ==="
if [ ! -x "$JDK/bin/java" ]; then
  curl -sL "https://api.adoptium.net/v3/binary/latest/21/ga/linux/x64/jdk/hotspot/normal/eclipse" -o "$W/jdk.tar.gz"
  mkdir -p "$JDK"
  tar xf "$W/jdk.tar.gz" -C "$JDK" --strip-components=1
  rm -f "$W/jdk.tar.gz"
fi
"$JDK/bin/java" -version 2>&1 | head -1
log "=== JDK done ==="

log "=== STEP 2: Flutter SDK ==="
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
flutter config --no-analytics --jdk-dir "$JDK" >/dev/null 2>&1
flutter precache --android >/dev/null 2>&1
flutter --version 2>&1 | head -2
log "=== Flutter done ==="

log "=== STEP 3: Android cmdline-tools + packages ==="
cd "$W"
curl -sL https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip -o cmdtools.zip
mkdir -p "$SDK/cmdline-tools"
unzip -q cmdtools.zip -d "$SDK/cmdline-tools"
mv "$SDK/cmdline-tools/cmdline-tools" "$SDK/cmdline-tools/latest"
rm -f cmdtools.zip
export ANDROID_HOME="$SDK"
export JAVA_HOME="$JDK"
export PATH="$SDK/cmdline-tools/latest/bin:$PATH"
touch "$SDK/repositories.cfg"
yes | sdkmanager --licenses >/dev/null 2>&1
yes | sdkmanager --install "platform-tools" "platforms;android-36" "build-tools;36.0.0" "build-tools;35.0.0" > "$W/sdk_install.log" 2>&1
log "SDK packages: $(tail -1 $W/sdk_install.log)"
log "=== STEP 4: NDK stub (bypass CXX, llvm-strip -> GNU strip) ==="
for V in 27.0.12077973 28.2.13676358; do
  NDK="$SDK/ndk/$V"
  mkdir -p "$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin"
  cat > "$NDK/source.properties" <<EOF
Pkg.Desc = Android NDK
Pkg.Revision = $V
Pkg.AbstractName = NDK
EOF
  ln -sf /usr/bin/strip "$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-strip"
  ln -sf /usr/bin/objcopy "$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-objcopy"
done
log "=== ENV SUMMARY ==="
flutter --version 2>/dev/null | head -2
"$JDK/bin/java" -version 2>&1 | head -1
ls "$SDK/build-tools" 2>/dev/null
df -h / | tail -1
log "=== SETUP COMPLETE ==="
