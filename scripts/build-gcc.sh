#!/bin/sh
# Build and install r88-elf-gcc (C only) and libgcc from the gcc fork's r88
# branch, then the runtime (libr88rt, crt0, bsp/) in its tool directory.
#
#   scripts/build-gcc.sh [SOURCE [PREFIX]]
#
# SOURCE: the gcc checkout (default: ../gcc beside this repository).
# PREFIX: where to install (default: ../r88-build/install), which must hold
# the binutils already (scripts/build-binutils.sh). The build directory is
# ../r88-build/gcc. GMP, MPFR and MPC are built with GCC if the source has
# them (gmp, mpfr and mpc in it, from contrib/download_prerequisites), as
# for a release, which then needs no libraries of the host's; otherwise
# they come from Homebrew if it has them, or the system.
# The manuals aren't built, so texinfo isn't needed.
#
# R88_RELOCATABLE=1 builds a GCC that can be moved, for a release: it finds
# r88-elf-as and r88-elf-ld beside itself (its tool directory's as and ld)
# rather than at the paths they have here.
#
# On Windows, run it in an MSYS2 UCRT64 shell. GCC's build programs
# (gengtype, ...) are then native and can't open MSYS paths (/c/...), so
# configure gets Windows ones (C:/...).
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=${1:-$HERE/../gcc}
PREFIX=${2:-$HERE/../r88-build/install}
BUILD=$HERE/../r88-build/gcc
JOBS=4  # each compile of GCC's own sources can take a few GB
mkdir -p "$BUILD"
case "$(uname -s)" in
MINGW*|MSYS*) PWD_OPT=-W EXE=.exe ;;
*) PWD_OPT= EXE= ;;
esac
SRC=$(cd "$SRC" && pwd $PWD_OPT)
# libgcc's build runs r88-elf-ar and the rest by name
export PATH="$(cd "$PREFIX" && pwd)/bin:$PATH"
PREFIX=$(cd "$PREFIX" && pwd $PWD_OPT)
if [ ! -x "$PREFIX/bin/r88-elf-as$EXE" ]; then
	echo "no binutils in $PREFIX: run scripts/build-binutils.sh first" >&2
	exit 1
fi
WITH_TOOLS="--with-as=$PREFIX/bin/r88-elf-as$EXE --with-ld=$PREFIX/bin/r88-elf-ld$EXE"
[ -n "$R88_RELOCATABLE" ] && WITH_TOOLS=
LIBS=
if [ ! -e "$SRC/gmp" ] && command -v brew >/dev/null 2>&1; then
	for lib in gmp:gmp mpfr:mpfr mpc:libmpc; do
		dir=$(brew --prefix "${lib#*:}" 2>/dev/null) && LIBS="$LIBS --with-${lib%%:*}=$dir"
	done
fi
cd "$BUILD"
# Built before constructors went in .init_array (M5): configure again
if [ -f config.status ] && ! grep -q enable-initfini-array config.status; then
	rm -f config.status gcc/config.status gcc/Makefile
fi
# Built before gas had call-frame directives: the same
if grep -qs 'define HAVE_GAS_CFI_DIRECTIVE 0' gcc/auto-host.h; then
	rm -f config.status gcc/config.status gcc/config.cache gcc/Makefile gcc/auto-host.h
fi
if [ ! -f config.status ]; then
	"$SRC/configure" --target=r88-elf --prefix="$PREFIX" --enable-languages=c \
		--disable-nls --disable-shared --disable-threads --disable-libssp \
		--disable-libquadmath --disable-libgomp --disable-libatomic \
		--disable-lto --disable-multilib --without-headers --with-newlib \
		--enable-initfini-array \
		$WITH_TOOLS $LIBS MAKEINFO=true
fi
# libgcc.a is added to, not rewritten: remove it, so that functions
# config/r88/t-r88 now leaves out (libr88rt's) don't linger in it
rm -f r88-elf/libgcc/libgcc.a
make -j"$JOBS" MAKEINFO=true all-gcc all-target-libgcc
make MAKEINFO=true install-gcc install-target-libgcc
R88_CC="$PREFIX/bin/r88-elf-gcc" "$HERE/scripts/build-runtime.sh" "$PREFIX/r88-elf"
echo "Installed in $PREFIX/bin: add it to PATH"
