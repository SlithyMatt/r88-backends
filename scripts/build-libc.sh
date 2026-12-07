#!/bin/sh
# Build the C library, picolibc, with one of the two compilers, and install
# it in that compiler's sysroot.
#
#   scripts/build-libc.sh gcc|clang [SYSROOT]
#
# SYSROOT: where to install (default: GCC's tool directory,
# ../r88-build/install/r88-elf, or Clang's sysroot, ../r88-build/llvm/r88-elf).
# picolibc's r88 port is on the r88 branch of SlithyMatt/picolibc, checked
# out in ../picolibc. Building needs Meson and Ninja: $MESON, or
# ../r88-build/venv/bin/meson, or meson on PATH. The build is in
# ../r88-build/picolibc-gcc or picolibc-clang.
#
# The sysroot gets include/ (the headers) and lib/libc.a, which holds libm
# too (libm.a is empty, for -lm), and libc/stdio.c, the standard streams.
#
# printf and scanf are the integer-only versions (picolibc's "i"), since the
# floating-point ones are some 50 KB. Link with
# -Wl,--defsym=vfprintf=__f_vfprintf (and vfscanf=__f_vfscanf) for float
# ones, or __d_ for double; both drivers do this for
# -DPICOLIBC_FLOAT_PRINTF_SCANF and -DPICOLIBC_DOUBLE_PRINTF_SCANF, as
# picolibc's own specs do.
#
# On Windows, run it in an MSYS2 UCRT64 shell: Meson and the tools it runs
# are native, so they get Windows paths (C:/...).
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
case "$(uname -s)" in
MINGW*|MSYS*) PWD_OPT=-W EXE=.exe ;;
*) PWD_OPT= EXE= ;;
esac
WS=$(cd "$HERE/.." && pwd $PWD_OPT)
COMPILER=$1
case "$COMPILER" in
gcc)
	CC="$WS/r88-build/install/bin/r88-elf-gcc$EXE"
	SYSROOT=${2:-$WS/r88-build/install/r88-elf}
	;;
clang)
	CC="$WS/r88-build/llvm/bin/clang$EXE"
	CFLAGS_TARGET="'--target=r88', "
	SYSROOT=${2:-$WS/r88-build/llvm/r88-elf}
	;;
*)
	echo "usage: $0 gcc|clang [SYSROOT]" >&2
	exit 2
	;;
esac
SRC=$WS/picolibc
BUILD=$WS/r88-build/picolibc-$COMPILER
TOOLS=$WS/r88-build/install/bin
MESON=${MESON:-$WS/r88-build/venv/bin/meson}
[ -x "$MESON" ] || MESON=meson
[ -d "$SRC/libc/machine/r88" ] || {
	echo "$0: no picolibc r88 port in $SRC (git clone -b r88 https://github.com/SlithyMatt/picolibc.git ../picolibc)" >&2
	exit 1
}
mkdir -p "$BUILD" "$SYSROOT"
SYSROOT=$(cd "$SYSROOT" && pwd $PWD_OPT)

cat > "$BUILD/cross.txt" <<EOF
[binaries]
c = ['$CC', ${CFLAGS_TARGET}'-nostdlib']
ar = '$TOOLS/r88-elf-ar$EXE'
as = '$TOOLS/r88-elf-as$EXE'
nm = '$TOOLS/r88-elf-nm$EXE'
strip = '$TOOLS/r88-elf-strip$EXE'

[host_machine]
system = 'none'
cpu_family = 'r88'
cpu = 'r88'
endian = 'little'

[properties]
skip_sanity_check = true
default_alignment = 1
EOF

rm -rf "$BUILD/build"
# The prefix is /, and the install goes to $SYSROOT through DESTDIR: Meson
# takes only a POSIX path as the prefix for a target that isn't Windows
MSYS2_ARG_CONV_EXCL=-Dprefix= "$MESON" setup --cross-file "$BUILD/cross.txt" \
	-Dmultilib=false -Dpicocrt=false -Dsemihost=false -Dtests=false \
	-Dspecsdir=none -Dsingle-thread=true -Dthread-local-storage=false \
	-Dformat-default=integer -Dio-float-exact=false \
	-Dprefix=/ -Dincludedir=include -Dlibdir=lib \
	--buildtype=minsize "$BUILD/build" "$SRC" > "$BUILD/setup.log"
ninja -C "$BUILD/build" -j4 > "$BUILD/build.log"
DESTDIR="$SYSROOT" ninja -C "$BUILD/build" install > "$BUILD/install.log"
# picolibc's linker scripts are for other targets: the boards have theirs
rm -f "$SYSROOT"/lib/picolibc*.ld

# The standard streams, on __r88_putc and __r88_getc
if [ "$COMPILER" = clang ]; then
	"$CC" --target=r88 -Os -isystem "$SYSROOT/include" -c -o "$BUILD/r88_stdio.o" "$HERE/libc/stdio.c"
else
	"$CC" -Os -isystem "$SYSROOT/include" -c -o "$BUILD/r88_stdio.o" "$HERE/libc/stdio.c"
fi
"$TOOLS/r88-elf-ar" rcs "$SYSROOT/lib/libc.a" "$BUILD/r88_stdio.o"
echo "Installed picolibc in $SYSROOT"
