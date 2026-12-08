#!/bin/sh
# Check a toolchain package from scripts/package.sh where it was never
# built: unpack it into a new directory, compile examples/hello.c and a
# program that uses printf and double with it, and run that one on mremu
# if there is one ($MREMU, or ../misterocket/emu/mremu).
#
#   scripts/test-package.sh TOOLCHAIN_ARCHIVE [SDK_ZIP]
#
# With the SDK package too, build its library with another setting
# (TEXT_LAYER=1) the way its API reference says, and link the demo with it.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
WS=$(cd "$HERE/.." && pwd)
ARCHIVE=$1
SDKZIP=$2
[ -f "$ARCHIVE" ] || { echo "usage: $0 TOOLCHAIN_ARCHIVE [SDK_ZIP]" >&2; exit 2; }
PYTHON=${PYTHON:-$(command -v python3 || command -v python)}
MREMU=${MREMU:-$WS/misterocket/emu/mremu}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

unpack() {
	case $1 in
	*.zip) "$PYTHON" -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$1" "$2"
	       find "$2" -path '*/bin/*' -type f -exec chmod +x {} + 2>/dev/null || true ;;
	*) tar -xJf "$1" -C "$2" ;;
	esac
}

unpack "$ARCHIVE" "$TMP"
TC=$(cd "$TMP"/r88-* && pwd)
case $(basename "$TC") in
r88-gcc-*) CC="$TC/bin/r88-elf-gcc" ;;
r88-clang-*) CC="$TC/bin/clang --target=r88" ;;
*) echo "$0: not a toolchain package: $ARCHIVE" >&2; exit 2 ;;
esac
OBJCOPY=$TC/bin/r88-elf-objcopy
fail() { echo "FAIL: $*" >&2; exit 1; }

cd "$TMP"
$CC -O2 -o hello.elf "$HERE/examples/hello.c" || fail "examples/hello.c doesn't build"
"$OBJCOPY" -O binary hello.elf hello.R88 || fail "objcopy"
echo "ok: examples/hello.c builds ($(wc -c < hello.R88 | tr -d ' ') bytes)"

cat > printf.c <<'EOF'
#include <math.h>
#include <stdio.h>
int main(void)
{
	volatile double two = 2.0;
	printf("hello %d %ld\n", 42, (long)(sqrt(two) * 1e6));
	return 0;
}
EOF
$CC -Os -o printf.elf printf.c || fail "printf.c doesn't build"
"$OBJCOPY" -O binary printf.elf printf.R88 || fail "objcopy"
echo "ok: printf and double build"
if [ -x "$MREMU" ]; then
	out=$("$MREMU" --headless --no-save --semihost --frames 600 printf.R88) || fail "printf.R88 exits with $?"
	[ "$out" = "hello 42 1414213" ] || fail "printf.R88 prints '$out'"
	echo "ok: printf.R88 runs on mremu"
else
	echo "(no mremu: not run)"
fi

if [ -n "$SDKZIP" ]; then
	unpack "$SDKZIP" "$TMP/sdk"
	cd "$TMP"/sdk/misterocket-sdk-c-*
	[ -s docs/MiSTeRocket_SDK_C_API.pdf ] || fail "the SDK has no PDF"
	# As the reference's "Settings" says
	mkdir lib2
	for f in src/libmisterocket/*.s src/wrappers/*.s src/glue/*.s; do
		case $f in */entry.s) continue ;; esac
		"$TC/bin/r88-elf-as" --noexecstack --defsym TEXT_LAYER=1 -I src/libmisterocket \
			-o lib2/$(basename $(dirname $f))_$(basename $f .s).o $f || fail "assembling $f"
	done
	"$TC/bin/r88-elf-ar" rcs lib2/libmisterocket.a lib2/*.o
	$CC -O2 -DTEXT_LAYER=1 -Llib2 -Wl,-t -o hello.elf examples/hello.c > trace.txt ||
		fail "hello.c with TEXT_LAYER=1"
	grep -q 'lib2/libmisterocket.a' trace.txt || fail "the linker didn't take lib2/libmisterocket.a"
	echo "ok: the SDK's library builds with TEXT_LAYER=1 and links"
fi
echo "PASS: $(basename "$ARCHIVE")"
