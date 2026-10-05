#!/bin/bash
# Toolchain restore for FLAREX KING builds (wipe 18 recovery)
set -e
exec > /home/z/my-project/scripts/toolchain_install.log 2>&1

echo "=== [1/5] JDK 21 ==="
if [ ! -x /home/z/jdk/bin/java ]; then
  cd /home/z
  curl -sL -o jdk.tar.gz "https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.5%2B11/OpenJDK21U-jdk_x64_linux_hotspot_21.0.5_11.tar.gz"
  tar xzf jdk.tar.gz && mv jdk-21.0.5+11 jdk && rm jdk.tar.gz
fi
/home/z/jdk/bin/java -version

echo "=== [2/5] Android SDK cmdline + platform 36 + build-tools 36 ==="
mkdir -p /home/z/android-sdk/cmdline-tools
cd /home/z
if [ ! -d android-sdk/cmdline-tools/latest ]; then
  curl -sL -o cmdtools.zip "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip"
  unzip -q cmdtools.zip -d android-sdk/cmdline-tools && mv android-sdk/cmdline-tools/cmdline-tools android-sdk/cmdline-tools/latest && rm cmdtools.zip
fi
export ANDROID_HOME=/home/z/android-sdk
yes | /home/z/android-sdk/cmdline-tools/latest/bin/sdkmanager --licenses > /dev/null 2>&1 || true
/home/z/android-sdk/cmdline-tools/latest/bin/sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0" > /dev/null

echo "=== [3/5] Flutter 3.47.6 ==="
cd /home/z
if [ ! -x /home/z/flutter/bin/flutter ]; then
  curl -sL -o fl.tar.xz "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.47.6-stable.tar.xz" || \
  curl -sL -o fl.tar.xz "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.47.0-stable.tar.xz"
  tar xf fl.tar.xz && rm fl.tar.xz
fi
export PATH=/home/z/flutter/bin:$PATH
git config --global --add safe.directory /home/z/flutter 2>/dev/null || true

echo "=== [4/5] pub get ==="
cd /home/z/my-project/reelzo
/home/z/flutter/bin/flutter config --jdk-dir /home/z/jdk > /dev/null
/home/z/flutter/bin/flutter pub get

echo "=== [5/5] Gradle 9.3.1 wrapper check ==="
ls gradle/wrapper/gradle-wrapper.properties && grep distributionUrl gradle/wrapper/gradle-wrapper.properties

echo "=== TOOLCHAIN READY ==="
