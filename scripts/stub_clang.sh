#!/bin/sh
# FLAREX STUB compiler — the only CMake project in the build is the EMPTY
# flutter gradle placeholder CMakeLists; nothing is genuinely compiled.
# Strips stub sysroot flags + Android-only machine flags, runs host gcc/g++.
args=""
skip=0
for a in "$@"; do
  if [ $skip = 1 ]; then skip=0; continue; fi
  case "$a" in
    --sysroot=/home/z/android-sdk/ndk/*) ;;
    -isystem) skip=1 ;;
    -isystem/home/z/android-sdk/ndk/*) ;;
    -mthumb|-mthumb-interwork) ;;
    -mfloat-abi=*|-mfpu=*|-march=*|-mcpu=*) ;;
    -Wl,--fix-cortex-a8) ;;
    *) args="$args $a" ;;
  esac
done
exec /usr/bin/gcc $args
