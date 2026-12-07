#!/bin/sh
# Build the C runtime and install it, with the board files, where clang
# --target=r88 looks for them: its sysroot, r88-elf beside clang's bin
# directory.
#
#   scripts/build-runtime.sh [SYSROOT]
#
# SYSROOT: where to install (default: ../r88-build/llvm/r88-elf). Run
# scripts/build-binutils.sh and scripts/build-llvm.sh first: this uses
# ../r88-build/install/bin/r88-elf-* and ../r88-build/llvm/bin/clang.
#
# The sysroot gets:
#   lib/crt0.o        startup, from runtime/crt0.s
#   lib/libr88rt.a    the compiler's helpers (runtime/*.c)
#   lib/bsp/          the linker scripts and the bank packer, from bsp/
#   bin/r88-elf-ld    a link to the linker, for the driver to run
#   include/          the C library's headers, once there is one (M5)
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
WS=$(cd "$HERE/.." && pwd)
SYSROOT=${1:-$WS/r88-build/llvm/r88-elf}
CLANG=$WS/r88-build/llvm/bin/clang
TOOLS=$WS/r88-build/install/bin
mkdir -p "$SYSROOT/lib" "$SYSROOT/bin" "$SYSROOT/include"
SYSROOT=$(cd "$SYSROOT" && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

"$TOOLS/r88-elf-as" -o "$SYSROOT/lib/crt0.o" "$HERE/runtime/crt0.s"
for src in "$HERE"/runtime/*.c; do
	"$CLANG" --target=r88 -Os -ffreestanding -c -o "$TMP/$(basename "$src" .c).o" "$src"
done
rm -f "$SYSROOT/lib/libr88rt.a"
"$TOOLS/r88-elf-ar" rcs "$SYSROOT/lib/libr88rt.a" "$TMP"/*.o

rm -rf "$SYSROOT/lib/bsp"
cp -R "$HERE/bsp" "$SYSROOT/lib/bsp"
ln -sf "$TOOLS/r88-elf-ld" "$SYSROOT/bin/r88-elf-ld"
echo "Installed the runtime in $SYSROOT"
