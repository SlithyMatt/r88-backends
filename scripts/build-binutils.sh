#!/bin/sh
# Build and install the Rocket88 binutils (r88-elf-as, -ld, -objdump, ...)
# from the binutils-gdb fork's r88 branch.
#
#   scripts/build-binutils.sh [SOURCE [PREFIX]]
#
# SOURCE: the binutils-gdb checkout (default: ../binutils-gdb beside this
# repository). PREFIX: where to install (default: ../r88-build/install).
# The build directory is ../r88-build/binutils. The manuals aren't built, so
# texinfo isn't needed.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=$(cd "${1:-$HERE/../binutils-gdb}" && pwd)
PREFIX=${2:-$HERE/../r88-build/install}
BUILD=$HERE/../r88-build/binutils
JOBS=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)
mkdir -p "$BUILD" "$PREFIX"
PREFIX=$(cd "$PREFIX" && pwd)
cd "$BUILD"
if [ ! -f config.status ]; then
	"$SRC/configure" --target=r88-elf --prefix="$PREFIX" \
		--disable-gdb --disable-gdbserver --disable-sim --disable-nls \
		--disable-gprofng --without-zstd MAKEINFO=true
fi
make -j"$JOBS" MAKEINFO=true all-gas all-ld all-binutils
make MAKEINFO=true install-gas install-ld install-binutils
echo "Installed in $PREFIX/bin: add it to PATH"
