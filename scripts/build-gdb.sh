#!/bin/sh
# Build and install the Rocket88 GDB (r88-elf-gdb) from the binutils-gdb
# fork's r88 branch. It debugs programs running on mremu through its GDB
# stub (mremu --gdb PORT, then "target remote :PORT").
#
#   scripts/build-gdb.sh [SOURCE [PREFIX]]
#
# SOURCE: the binutils-gdb checkout (default: ../binutils-gdb beside this
# repository). PREFIX: where to install (default: ../r88-build/install).
# The build directory is ../r88-build/gdb-release. The manuals aren't built, so
# texinfo isn't needed.
#
# GDB needs GMP and MPFR: Homebrew's on macOS, the system's (libgmp-dev,
# libmpfr-dev) on Linux, MSYS2's on Windows. On Linux and macOS they are
# linked statically, so the release packages need neither: configure is
# pointed at a directory that holds only their static libraries. MSYS2's
# headers are for its DLLs, which scripts/package.sh copies beside the
# programs, as it does for GCC's. GDB is built without Python,
# expat and the other optional libraries for the same reason; the Rocket88
# target needs none of them.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=$(cd "${1:-$HERE/../binutils-gdb}" && pwd)
PREFIX=${2:-$HERE/../r88-build/install}
BUILD=$HERE/../r88-build/gdb-release
JOBS=${R88_COMPILE_JOBS:-4}
mkdir -p "$BUILD" "$PREFIX"
PREFIX=$(cd "$PREFIX" && pwd)
CC=${CC:-gcc}

# Copy a library's static archive to $DEPS/lib, and give its header
# directory if the compiler wouldn't find it ($1: gmp or mpfr)
DEPS=$BUILD/deps
rm -rf "$DEPS"
mkdir -p "$DEPS/lib"
static_lib() {
	inc=
	if command -v brew >/dev/null 2>&1 && d=$(brew --prefix "$1" 2>/dev/null) &&
		[ -f "$d/lib/lib$1.a" ]; then
		a=$d/lib/lib$1.a inc=$d/include
	else
		a=$($CC -print-file-name="lib$1.a")
	fi
	if [ ! -f "$a" ]; then
		echo "$0: no static lib$1.a: install $1 (Linux: lib$1-dev)" >&2
		exit 1
	fi
	cp "$a" "$DEPS/lib/"
	[ -z "$inc" ] || echo "--with-$1-include=$inc"
}
case "$(uname -s)" in
MINGW*|MSYS*)
	LIB_OPTS=
	;;
*)
	static_lib gmp > "$DEPS/gmp.opt"
	static_lib mpfr > "$DEPS/mpfr.opt"
	LIB_OPTS="--with-gmp-lib=$DEPS/lib --with-mpfr-lib=$DEPS/lib"
	LIB_OPTS="$LIB_OPTS $(cat "$DEPS/gmp.opt") $(cat "$DEPS/mpfr.opt")"
	;;
esac

cd "$BUILD"
# A build configured another way (with the shared libraries) is configured
# again
if [ -f config.status ] && [ -n "$LIB_OPTS" ] &&
	! grep -q -- "--with-gmp-lib=$DEPS/lib" config.status; then
	rm -f config.status gdb/config.status
fi
if [ ! -f config.status ]; then
	"$SRC/configure" --target=r88-elf --prefix="$PREFIX" \
		$LIB_OPTS \
		--disable-binutils --disable-gas --disable-ld --disable-gold --disable-gprof \
		--disable-gprofng --disable-sim --disable-gdbserver --disable-nls \
		--disable-werror --disable-source-highlight --without-zstd --without-python \
		--without-guile --without-expat --without-lzma --without-babeltrace \
		--without-debuginfod --without-xxhash --without-intel-pt \
		MAKEINFO=true
fi
make -j"$JOBS" MAKEINFO=true all-gdb
make MAKEINFO=true install-gdb
echo "Installed $PREFIX/bin/r88-elf-gdb"
