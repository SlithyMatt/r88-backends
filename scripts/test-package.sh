#!/bin/sh
# Check a toolchain package from scripts/package.sh where it was never
# built: unpack it into a new directory, compile examples/hello.c and a
# program that uses printf and double with it, and run that one on mremu
# if there is one ($MREMU, or ../misterocket/emu/mremu). Then check that
# r88-elf-gdb reads a program's debug information and, with mremu, that it
# stops at a breakpoint through mremu's GDB stub and backtraces, across
# code banks too, and steps.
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

# GDB: stop in a function, then a backtrace through the call-frame info
GDB=$TC/bin/r88-elf-gdb
[ -x "$GDB" ] || [ -x "$GDB.exe" ] || fail "no r88-elf-gdb"
cat > square.c <<'EOF'
#include <stdio.h>
static int square(int x)
{
	return x * x;
}
int main(void)
{
	printf("%d\n", square(7));
	return 0;
}
EOF
$CC -g -O0 -o square.elf square.c || fail "square.c doesn't build with -g"
"$OBJCOPY" -O binary square.elf square.R88 || fail "objcopy"
out=$("$GDB" -nx -batch -ex "info line square" square.elf 2>&1) ||
	fail "r88-elf-gdb doesn't run: $out"
case $out in *'"square.c"'*) ;; *) fail "r88-elf-gdb reads no line table: $out" ;; esac
echo "ok: r88-elf-gdb reads the debug information"
# debug PROGRAM FUNCTION [COMMAND]: stop in FUNCTION on mremu, run the GDB
# command and backtrace, into $out
debug() {
	port=$("$PYTHON" -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
	"$MREMU" --headless --no-save --semihost --gdb "$port" "$1.R88" > mremu-gdb.txt 2>&1 &
	emu=$!
	out=
	for i in 1 2 3 4 5 6 7 8 9 10; do
		sleep 1
		out=$("$GDB" -nx -batch -ex "target remote 127.0.0.1:$port" -ex "break $2" \
			-ex continue -ex "${3:-frame}" -ex bt -ex kill "$1.elf" 2>&1) && break
	done
	kill $emu 2>/dev/null || true
	wait $emu 2>/dev/null || true
}
if [ -x "$MREMU" ]; then
	debug square square
	case $out in
	*'#0  square (x=7) at square.c:4'*'in main () at square.c:8'*) ;;
	*) fail "r88-elf-gdb on mremu: $out" ;;
	esac
	echo "ok: r88-elf-gdb stops at a breakpoint on mremu and backtraces"

	# From one code bank to another and back to the main one, through the
	# stubs, which GDB unwinds itself
	cat > banks.c <<'EOF'
#include <stdio.h>
__attribute__((noinline, bank(9))) int leaf(int x)
{
	volatile int y = x;
	return y + 1;
}
__attribute__((noinline, bank(8))) int mid(int x)
{
	volatile int r = leaf(x + 1);
	return r + 2;
}
int main(void)
{
	printf("%d\n", mid(5));
	return 0;
}
EOF
	$CC -g -O0 -o banks.elf banks.c || fail "banks.c doesn't build"
	"$OBJCOPY" -O binary banks.elf banks.R88 || fail "objcopy"
	debug banks leaf
	case $out in
	*'#0  leaf (x=6) at banks.c:4'*' in mid (x=5) at banks.c:9'*' in main () at banks.c:14'*) ;;
	*) fail "r88-elf-gdb across code banks: $out" ;;
	esac
	echo "ok: r88-elf-gdb backtraces across code banks"
	debug banks mid step
	case $out in
	*'#0  leaf (x=6) at banks.c:4'*' in mid (x=5) at banks.c:9'*) ;;
	*) fail "r88-elf-gdb stepping into a code bank: $out" ;;
	esac
	echo "ok: r88-elf-gdb steps into a function in another code bank"

	# Over the SDK's routines and the runtime's, which have no line numbers
	cat > sdkstep.c <<'EOF'
#include <misterocket/sdk.h>
int main(void)
{
	volatile int a = 3;
	text_init();
	a = a * 7;
	wait_frame();
	a++;
	return 0;
}
EOF
	$CC -g -O0 -o sdkstep.elf sdkstep.c || fail "sdkstep.c doesn't build"
	"$OBJCOPY" -O binary sdkstep.elf sdkstep.R88 || fail "objcopy"
	debug sdkstep main "next 4"
	case $out in
	*'#0  main () at sdkstep.c:8'*) ;;
	*) fail "r88-elf-gdb stepping over SDK routines: $out" ;;
	esac
	echo "ok: r88-elf-gdb steps over SDK routines"

	# Optimized code: arguments in registers, the caller's kept across the
	# call in __r8-__r15
	cp "$HERE/tests/debug/vars.c" vars.c
	$CC -g -O2 -o vars.elf vars.c || fail "vars.c doesn't build"
	"$OBJCOPY" -O binary vars.elf vars.R88 || fail "objcopy"
	debug vars inner
	case $out in
	*'#0  inner (c=6 '*'i=1001, '*'p=0x'*'<x>)'*'#1  '*' in mid ('*'i=1000, '*'p=0x'*'<x>)'*) ;;
	*) fail "r88-elf-gdb showing values in registers: $out" ;;
	esac
	echo "ok: r88-elf-gdb shows values in registers"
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
