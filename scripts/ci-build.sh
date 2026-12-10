#!/bin/sh
# Build one release package from nothing, as CI does: get the repositories
# it needs at the commits scripts/forks.txt pins, build, and package.
#
#   scripts/ci-build.sh gcc|clang|sdk VERSION [OUTDIR]
#
# gcc:   binutils, GDB, GCC (relocatable, with GMP, MPFR and MPC built in, but
#        on Windows, where they are MSYS2's DLLs), the runtime and picolibc
# clang: binutils, GDB, LLVM and Clang, the runtime and picolibc
# sdk:   binutils, and the SDK package with its PDF (which needs the Python
#        package markdown and Chrome: scripts/make-pdf.py)
#
# Everything is built beside this repository, in ../r88-build, as the build
# scripts do; OUTDIR (default ../r88-build/dist) gets the archive. Then
# scripts/test-package.sh checks it.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
WS=$(cd "$HERE/.." && pwd)
KIND=$1
VERSION=$2
OUT=${3:-$WS/r88-build/dist}
S=$HERE/scripts
case "$(uname -s)" in
MINGW*|MSYS*) WINDOWS=1 ;;
*) WINDOWS= ;;
esac

case $KIND in
gcc)
	"$S/get-forks.sh" binutils-gdb gcc picolibc
	if [ -z "$WINDOWS" ] && [ ! -e "$WS/gcc/gmp" ]; then
		(cd "$WS/gcc" && ./contrib/download_prerequisites --no-isl)
	fi
	"$S/build-binutils.sh"
	"$S/build-gdb.sh"
	R88_RELOCATABLE=1 "$S/build-gcc.sh"
	"$S/build-libc.sh" gcc
	;;
clang)
	"$S/get-forks.sh" binutils-gdb llvm-project picolibc
	"$S/build-binutils.sh"
	"$S/build-gdb.sh"
	"$S/build-llvm.sh"
	"$S/build-runtime.sh"
	"$S/build-libc.sh" clang
	;;
sdk)
	"$S/get-forks.sh" binutils-gdb
	"$S/build-binutils.sh"
	;;
*)
	echo "usage: $0 gcc|clang|sdk VERSION [OUTDIR]" >&2
	exit 2
	;;
esac
"$S/package.sh" "$KIND" "$VERSION" "$OUT"
