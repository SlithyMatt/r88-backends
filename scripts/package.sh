#!/bin/sh
# Package a built toolchain, or the SDK for C, as a release archive.
#
#   scripts/package.sh gcc|clang|sdk VERSION [OUTDIR]
#
# gcc:   r88-gcc-VERSION-HOST.tar.xz (.zip on Windows): binutils, r88-elf-gdb,
#        r88-elf-gcc
#        and its sysroot (picolibc, the runtime, libmisterocket, the board
#        files), from ../r88-build/install, as scripts/build-binutils.sh,
#        build-gdb.sh, build-gcc.sh and build-libc.sh gcc leave it.
# clang: r88-clang-VERSION-HOST: clang, llvm-mc, llvm-objdump, llvm-readobj
#        and llc from ../r88-build/llvm, binutils and r88-elf-gdb from
#        ../r88-build/install,
#        and clang's sysroot, ../r88-build/llvm/r88-elf (build-runtime.sh,
#        build-libc.sh clang).
# sdk:   misterocket-sdk-c-VERSION.zip: the SDK's headers, libmisterocket.a
#        (assembled here, with the default settings), its sources, for a
#        library with other settings, the API reference as a PDF
#        (sdk-glue/API.md, through scripts/make-pdf.py) and examples/hello.c.
#        Needs the binutils in ../r88-build/install.
#
# HOST is linux-x64, macos-arm64, windows-x64 and so on. OUTDIR defaults to
# ../r88-build/dist. Each package unpacks into one directory, named as the
# archive, that works from wherever it is put: the drivers find their
# linker, sysroot and headers beside themselves. Host programs are
# stripped. On Windows, the MSYS2 DLLs that they need are copied beside
# them; on macOS, a program that needs a Homebrew library is an error.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
WS=$(cd "$HERE/.." && pwd)
KIND=$1
VERSION=$2
OUT=${3:-$WS/r88-build/dist}
if [ -z "$KIND" ] || [ -z "$VERSION" ]; then
	echo "usage: $0 gcc|clang|sdk VERSION [OUTDIR]" >&2
	exit 2
fi
case "$(uname -m)" in
x86_64|amd64) ARCH=x64 ;;
arm64|aarch64) ARCH=arm64 ;;
*) ARCH=$(uname -m) ;;
esac
EXE=
case "$(uname -s)" in
Linux) HOST=linux-$ARCH ;;
Darwin) HOST=macos-$ARCH ;;
MINGW*|MSYS*) HOST=windows-$ARCH EXE=.exe ;;
*) HOST=$(uname -s | tr A-Z a-z)-$ARCH ;;
esac
PYTHON=${PYTHON:-$(command -v python3 || command -v python)}
case $PYTHON in
*/*) PYTHON=$(cd "$(dirname "$PYTHON")" && pwd)/$(basename "$PYTHON") ;;
esac
INSTALL=$WS/r88-build/install
LLVM=$WS/r88-build/llvm
REV=$(git -C "$HERE" rev-parse --short HEAD 2>/dev/null || echo unknown)
BINUTILS="addr2line ar as c++filt elfedit ld ld.bfd nm objcopy objdump ranlib readelf size strings strip"

case $KIND in
gcc|clang) NAME=r88-$KIND-$VERSION-$HOST ;;
sdk) NAME=misterocket-sdk-c-$VERSION ;;
*) echo "$0: gcc, clang or sdk, not $KIND" >&2; exit 2 ;;
esac
mkdir -p "$OUT" "$WS/r88-build/stage"
OUT=$(cd "$OUT" && pwd)
STAGE=$WS/r88-build/stage/$NAME
rm -rf "$STAGE"
mkdir -p "$STAGE"

need() {
	[ -e "$1" ] || { echo "$0: no $1: build it first" >&2; exit 1; }
}

# Strip the host programs (not the Rocket88 libraries and objects)
strip_host() {
	case $HOST in
	macos-*) flags=-x ;;
	*) flags=--strip-unneeded ;;
	esac
	find "$@" -type f 2>/dev/null | while read -r f; do
		case $(file -b "$f") in
		*ELF*executable*|*ELF*shared*|*Mach-O*|*PE32*) strip $flags "$f" 2>/dev/null || true ;;
		esac
	done
}

# The Mach-O files that need a library from Homebrew
homebrew_libs() {
	find "$@" -type f 2>/dev/null | while read -r f; do
		case $(file -b "$f") in
		*Mach-O*) otool -L "$f" | awk -v f="$f" 'NR > 1 && $1 ~ /^\/(opt\/homebrew|usr\/local)\// { print f ": " $1 }' ;;
		esac
	done
}

# Make the host programs work without the build machine's libraries
host_libs() {
	case $HOST in
	windows-*)
		# The UCRT64 DLLs each program needs, beside it
		find "$@" -type f \( -name '*.exe' -o -name '*.dll' \) 2>/dev/null | while read -r f; do
			ldd "$f" 2>/dev/null | awk '$3 ~ /^\/ucrt64\// { print $3 }' | while read -r dll; do
				[ -e "$(dirname "$f")/$(basename "$dll")" ] || cp "$dll" "$(dirname "$f")/"
			done
		done
		;;
	macos-*)
		bad=$(homebrew_libs "$@")
		if [ -n "$bad" ]; then
			echo "$0: these need libraries that a Mac without Homebrew doesn't have:" >&2
			echo "$bad" >&2
			exit 1
		fi
		;;
	esac
}

# The sysroot's link to the linker: relative, so it still works when moved
relink_ld() {
	if [ -L "$1/r88-elf/bin/r88-elf-ld" ]; then
		rm -f "$1/r88-elf/bin/r88-elf-ld"
		ln -s ../../bin/r88-elf-ld "$1/r88-elf/bin/r88-elf-ld"
	fi
}

pins() {
	grep -v '^#' "$HERE/scripts/forks.txt" | awk 'NF == 4 { printf "  %-13s %s\n", $1, $4 }'
}

archive() {
	cd "$WS/r88-build/stage"
	case $1 in
	zip)
		rm -f "$OUT/$NAME.zip"
		"$PYTHON" - "$NAME" "$OUT/$NAME.zip" <<'EOF'
import os, sys, zipfile
name, out = sys.argv[1:]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, dirs, files in os.walk(name):
        dirs.sort()
        for f in sorted(files):
            p = os.path.join(root, f)
            info = zipfile.ZipInfo.from_file(p)
            info.compress_type = zipfile.ZIP_DEFLATED
            with open(p, "rb") as data:
                z.writestr(info, data.read())
EOF
		echo "$OUT/$NAME.zip"
		;;
	*)
		rm -f "$OUT/$NAME.tar.xz"
		tar -cf - "$NAME" | xz -T0 -9 > "$OUT/$NAME.tar.xz"
		echo "$OUT/$NAME.tar.xz"
		;;
	esac
}

toolchain_readme() {
	# $1: the compiler command, $2: what it is
	cat > "$STAGE/README.txt" <<EOF
Rocket88 toolchain: $2, version $VERSION, for $HOST

Compile and link a MiSTeRocket program, then make the .R88 file the core
and the emulator load:

  bin/$1 -O2 -o prog.elf prog.c
  bin/r88-elf-objcopy -O binary prog.elf prog.R88

-mboard=misterocket (the default), r88computer or rom picks the board. The C
library (picolibc), the runtime and, for MiSTeRocket, the SDK
(<misterocket/sdk.h>; its API reference is in the SDK package) are linked
without being asked. Add bin to PATH to use the tools by name.

To debug, build with -g, start the program in mremu with its GDB stub and
connect bin/r88-elf-gdb to it:

  mremu --gdb 1234 prog.R88
  bin/r88-elf-gdb prog.elf -ex "target remote 127.0.0.1:1234"

Linking needs Python 3: the bank packer, r88-bank, is a Python script. On
Windows, python.exe is found on PATH, or set R88_PYTHON to its path.
On macOS, if the system refuses to run the programs of a downloaded
archive, clear the quarantine: xattr -dr com.apple.quarantine $NAME

Built from r88-backends $REV, with:
$(pins)

Documentation: https://github.com/SlithyMatt/r88-backends
EOF
}

case $KIND in
gcc)
	need "$INSTALL/bin/r88-elf-gcc$EXE"
	need "$INSTALL/bin/r88-elf-gdb$EXE"
	need "$INSTALL/r88-elf/lib/libc.a"
	cp -R "$INSTALL/." "$STAGE/"
	rm -rf "$STAGE/share/man" "$STAGE/share/info" "$STAGE/share/locale"
	relink_ld "$STAGE"
	strip_host "$STAGE/bin" "$STAGE/libexec" "$STAGE/r88-elf/bin"
	host_libs "$STAGE/bin" "$STAGE/libexec" "$STAGE/r88-elf/bin"
	toolchain_readme r88-elf-gcc "binutils and GCC (C)"
	;;
clang)
	need "$LLVM/bin/clang$EXE"
	need "$INSTALL/bin/r88-elf-gdb$EXE"
	need "$LLVM/r88-elf/lib/libc.a"
	mkdir -p "$STAGE/bin" "$STAGE/lib"
	for t in clang llvm-mc llvm-objdump llvm-readobj llc; do
		cp -L "$LLVM/bin/$t$EXE" "$STAGE/bin/"
	done
	for t in $BINUTILS gdb; do
		[ -e "$INSTALL/bin/r88-elf-$t$EXE" ] && cp -L "$INSTALL/bin/r88-elf-$t$EXE" "$STAGE/bin/"
	done
	mkdir -p "$STAGE/share"
	cp -R "$INSTALL/share/gdb" "$STAGE/share/"
	cp -R "$LLVM/lib/clang" "$STAGE/lib/"
	cp -R "$LLVM/r88-elf" "$STAGE/r88-elf"
	relink_ld "$STAGE"
	strip_host "$STAGE/bin" "$STAGE/r88-elf/bin"
	host_libs "$STAGE/bin" "$STAGE/r88-elf/bin"
	toolchain_readme "clang --target=r88" "binutils and Clang (C)"
	;;
sdk)
	need "$INSTALL/bin/r88-elf-as$EXE"
	SDK=$HERE/sdk-glue
	mkdir -p "$STAGE/include" "$STAGE/lib" "$STAGE/src" "$STAGE/docs" "$STAGE/examples" "$STAGE/obj"
	cp -R "$SDK/include/misterocket" "$STAGE/include/"
	for d in libmisterocket wrappers glue; do
		cp -R "$SDK/$d" "$STAGE/src/"
	done
	rm -f "$STAGE/src/libmisterocket/manifest.json"
	for src in "$SDK"/libmisterocket/*.s "$SDK"/wrappers/*.s "$SDK"/glue/*.s; do
		[ "$(basename "$src")" = entry.s ] && continue
		"$INSTALL/bin/r88-elf-as" --noexecstack -I "$SDK/libmisterocket" \
			-o "$STAGE/obj/$(basename "$(dirname "$src")")_$(basename "$src" .s).o" "$src"
	done
	"$INSTALL/bin/r88-elf-ar" rcs "$STAGE/lib/libmisterocket.a" "$STAGE"/obj/*.o
	rm -rf "$STAGE/obj"
	cp "$SDK/API.md" "$STAGE/docs/"
	"$PYTHON" "$HERE/scripts/make-pdf.py" --subtitle "Version $VERSION (r88-backends $REV)" \
		"$SDK/API.md" "$STAGE/docs/MiSTeRocket_SDK_C_API.pdf"
	cp "$HERE/examples/hello.c" "$STAGE/examples/"
	SDKREV=$(sed -n 's/.*(misterocket \([0-9a-f]*\), sdk).*/\1/p' "$SDK/include/misterocket/sdk_defs.h" | head -1)
	cat > "$STAGE/README.txt" <<EOF
MiSTeRocket SDK for C, version $VERSION

The SDK's routines for C programs, with either Rocket88 compiler. Both
toolchain packages (r88-gcc and r88-clang) already have the headers and the
library in their sysroots, so a program needs nothing from here but the
documentation:

  docs/MiSTeRocket_SDK_C_API.pdf   the API reference (docs/API.md, as Markdown)
  examples/hello.c                 the MiSTeRocket hello demo in C
  include/misterocket/             the headers: sdk.h, sdk_defs.h, io.h, far_iter.h
  lib/libmisterocket.a             the library, with the default settings
  src/                             its sources, to build it with other
                                   settings (see "Settings" in the reference)

From the MiSTeRocket SDK at misterocket ${SDKREV:-?}, through r88-backends $REV.
EOF
	archive zip
	exit 0
	;;
esac

case $HOST in
windows-*) archive zip ;;
*) archive tar ;;
esac
