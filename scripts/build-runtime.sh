#!/bin/sh
# Build the C runtime and install it, with the board files, where clang
# --target=r88 looks for them: its sysroot, r88-elf beside clang's bin
# directory.
#
#   scripts/build-runtime.sh [SYSROOT]
#
# SYSROOT: where to install (default: ../r88-build/llvm/r88-elf; for GCC,
# its tool directory, ../r88-build/install/r88-elf). Run
# scripts/build-binutils.sh and scripts/build-llvm.sh first: this uses
# ../r88-build/install/bin/r88-elf-* and ../r88-build/llvm/bin/clang, or
# the compiler in $R88_CC (scripts/build-gcc.sh sets it to r88-elf-gcc).
#
# The sysroot gets:
#   lib/crt0.o            startup, from runtime/crt0.s
#   lib/libr88rt.a        the compiler's helpers (runtime/*.s), soft
#                         float included, and for Clang, __powisf2,
#                         __powidf2 and complex multiplication and
#                         division (__mulsc3, __muldc3, __divsc3,
#                         __divdc3) from compiler-rt, in ../llvm-project
#   lib/libmisterocket.a  the MiSTeRocket SDK (sdk-glue/libmisterocket,
#                         its C wrappers and the C glue, sdk-glue/glue)
#   include/misterocket/  its C headers
#   lib/bsp/              the linker scripts and the bank packer, from bsp/
#   bin/r88-elf-ld        a link to the linker, for the driver to run
#   bin/r88-ld            a link to lib/bsp/r88-ld, the linker r88-elf-gcc runs
#                         (on Windows, r88-ld.exe, which runs it with Python:
#                         bsp/r88-ld-win.c)
# The C library is scripts/build-libc.sh's.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
WS=$(cd "$HERE/.." && pwd)
SYSROOT=${1:-$WS/r88-build/llvm/r88-elf}
CC=${R88_CC:-"$WS/r88-build/llvm/bin/clang --target=r88"}
TOOLS=$WS/r88-build/install/bin
mkdir -p "$SYSROOT/lib" "$SYSROOT/bin" "$SYSROOT/include"
SYSROOT=$(cd "$SYSROOT" && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

"$TOOLS/r88-elf-as" -o "$SYSROOT/lib/crt0.o" "$HERE/runtime/crt0.s"
mkdir "$TMP/rt" "$TMP/sdk"
SOFT_FLOAT="powisf2 powidf2 mulsc3 muldc3 divsc3 divdc3"
for src in "$HERE"/runtime/*.c; do
	[ -e "$src" ] || continue  # (none, now)
	$CC -Os -ffreestanding -c -o "$TMP/rt/$(basename "$src" .c).o" "$src"
done
for src in "$HERE"/runtime/*.s; do
	[ "$(basename "$src")" = crt0.s ] && continue
	"$TOOLS/r88-elf-as" -o "$TMP/rt/$(basename "$src" .s).o" "$src"
done
# For Clang, what libgcc has: compiler-rt's powers (GCC has libgcc2's),
# and runtime/clang
case "$CC" in
*clang*)
	BUILTINS=$WS/llvm-project/compiler-rt/lib/builtins
	for f in $SOFT_FLOAT; do
		$CC -Os -ffreestanding -c -o "$TMP/rt/crt_$f.o" "$BUILTINS/$f.c"
	done
	# and what libgcc has that Clang calls: wide shifts, clz
	for src in "$HERE"/runtime/clang/*.c; do
		[ -e "$src" ] || continue  # (none, now)
		$CC -Os -ffreestanding -c -o "$TMP/rt/clang_$(basename "$src" .c).o" "$src"
	done
	for src in "$HERE"/runtime/clang/*.s; do
		"$TOOLS/r88-elf-as" -o "$TMP/rt/clang_$(basename "$src" .s).o" "$src"
	done
	;;
esac
rm -f "$SYSROOT/lib/libr88rt.a"
"$TOOLS/r88-elf-ar" rcs "$SYSROOT/lib/libr88rt.a" "$TMP"/rt/*.o

# libmisterocket: entry.s is _sdk_start's jump at $0000, for assembly
# programs only (crt0 has C's)
SDK=$HERE/sdk-glue
for src in "$SDK"/libmisterocket/*.s "$SDK"/wrappers/*.s "$SDK"/glue/*.s; do
	[ "$src" = "$SDK/libmisterocket/entry.s" ] && continue
	"$TOOLS/r88-elf-as" --noexecstack -I "$SDK/libmisterocket" \
		-o "$TMP/sdk/$(basename "$(dirname "$src")")_$(basename "$src" .s).o" "$src"
done
rm -f "$SYSROOT/lib/libmisterocket.a"
"$TOOLS/r88-elf-ar" rcs "$SYSROOT/lib/libmisterocket.a" "$TMP"/sdk/*.o
rm -rf "$SYSROOT/include/misterocket"
cp -R "$SDK/include/misterocket" "$SYSROOT/include/misterocket"

rm -rf "$SYSROOT/lib/bsp"
cp -R "$HERE/bsp" "$SYSROOT/lib/bsp"
ln -sf "$TOOLS/r88-elf-ld" "$SYSROOT/bin/r88-elf-ld"
case "$(uname -s)" in
MINGW*|MSYS*)
	# A native r88-elf-gcc can't run a Python script: r88-ld.exe runs
	# lib/bsp/r88-ld with python.exe
	rm -f "$SYSROOT/bin/r88-ld"
	${HOST_CC:-gcc} -O2 -municode -o "$SYSROOT/bin/r88-ld.exe" "$HERE/bsp/r88-ld-win.c"
	;;
*)
	ln -sf ../lib/bsp/r88-ld "$SYSROOT/bin/r88-ld"
	;;
esac
echo "Installed the runtime in $SYSROOT"
