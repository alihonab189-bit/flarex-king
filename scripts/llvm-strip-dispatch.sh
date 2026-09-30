#!/bin/bash
# llvm-strip dispatcher — routes ARM64/ARM32 ELF inputs to matching cross-strip.
export LD_LIBRARY_PATH=/home/z/my-project/workdir/binutils/rootfs/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
BU=/home/z/my-project/workdir/binutils/rootfs/usr/bin
for f in "$@"; do
  [ -f "$f" ] || continue
  sig=$(od -An -tx1 -N4 "$f" 2>/dev/null | tr -d ' \n')
  [ "$sig" = "7f454c46" ] || continue
  mach=$(od -An -tx1 -j18 -N2 "$f" 2>/dev/null | tr -d ' \n')
  if [ "$mach" = "b700" ]; then
    exec "$BU/aarch64-linux-gnu-strip" "$@"
  else
    exec "$BU/arm-linux-gnueabihf-strip" "$@"
  fi
done
exec "$BU/aarch64-linux-gnu-strip" "$@"
