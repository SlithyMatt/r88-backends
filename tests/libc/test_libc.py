#!/usr/bin/env python3
"""C library tests (M5): programs that use picolibc and libmisterocket,
compiled with each compiler at -O0 and -O2 through its driver, against
the installed sysroot (scripts/build-runtime.sh, scripts/build-libc.sh),
and run on mremu with --semihost. Each must print what the test expects
and exit with 0.

Also M5's exit criterion on the screen: examples/hello.c, the C port of
the MiSTeRocket demo/hello.asm, must draw the very same pictures as the
assembly demo, frame for frame, with a button and a key pressed.

    python3 tests/libc/test_libc.py [--compiler gcc|clang|both]
"""

import argparse
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WORKSPACE = os.path.dirname(REPO)
BUILD = os.path.join(WORKSPACE, "r88-build")
EMU = os.path.join(WORKSPACE, "misterocket", "emu", "mremu")
OBJCOPY = os.path.join(BUILD, "install", "bin", "r88-elf-objcopy")
COMPILERS = {
    "gcc": [os.path.join(BUILD, "install", "bin", "r88-elf-gcc")],
    "clang": [os.path.join(BUILD, "llvm", "bin", "clang"), "--target=r88"],
}
TIMEOUT = 120

STDIO_OUT = """[  -42|ab  |001f|Z|123456789|65535]
35
trunc 9
to stderr
!
read 42 and rocket
then 0
"""
# (program, compiler options, stdin, what it must print)
PROGRAMS = [
    ("hello.c", [], "", "Hello, world! 42 r88 beef\n"),
    ("stdio.c", [], "21 rocket\nrest\n", STDIO_OUT),
    ("stdlib.c", [], "", "ok\nat exit\ndestructor\n"),
    ("float.c", ["-DPICOLIBC_FLOAT_PRINTF_SCANF"], "", "3.142 1.23e+04 0.5\nok\n"),
    ("vram.c", [], "", "ABCDEFG 01ww456\n"),
]
# The demo's screen: frames to compare, and its input (a button, a key)
DEMO_FRAMES = [30, 45, 85]
DEMO_EVENTS = ["--event", "50,joy0,10", "--event", "60,joy0,0", "--event", "70,key,1C",
               "--event", "72,keyup,1C", "--fixed-random", "7"]

passed = failed = 0


def check(ok, what):
    global passed, failed
    if ok:
        passed += 1
    else:
        failed += 1
        print("FAIL:", what)


def run(cmd, stdin=""):
    try:
        p = subprocess.run(cmd, input=stdin, capture_output=True, text=True, timeout=TIMEOUT)
    except subprocess.TimeoutExpired:
        return None, "", "timed out"
    return p.returncode, p.stdout, p.stderr


def build(cc, src, opts, out):
    """The .R88 file, or None and the errors"""
    rc, _, err = run(cc + opts + ["-o", out + ".elf", src])
    if rc:
        return None, err.strip().splitlines()[-1] if err.strip() else "?"
    rc, _, err = run([OBJCOPY, "-O", "binary", out + ".elf", out + ".R88"])
    if rc:
        return None, err
    return out + ".R88", None


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--compiler", choices=["gcc", "clang", "both"], default="both")
    args = ap.parse_args()
    names = ["gcc", "clang"] if args.compiler == "both" else [args.compiler]
    work = tempfile.mkdtemp(prefix="r88libc-")

    # The assembly demo, assembled here with the SDK, as misterocket's own
    # emulator tests do (a checkout has no .R88 files)
    mr = os.path.join(WORKSPACE, "misterocket")
    asm_dir = os.path.join(mr, "rtl", "rocket88", "tools", "r88asm")
    if not os.path.exists(os.path.join(asm_dir, "r88asm")):
        run(["make", "-C", asm_dir])
    asm_demo = os.path.join(work, "hello.R88")
    run([os.path.join(asm_dir, "r88asm"), "-I", os.path.join(mr, "sdk"), "-o", asm_demo,
         os.path.join(mr, "demo", "hello.asm")])
    want = {}
    for f in DEMO_FRAMES:
        shot = os.path.join(work, "asm-%d.ppm" % f)
        run([EMU, "--headless", "--no-save", "--frames", str(f), "--screenshot", shot]
            + DEMO_EVENTS + [asm_demo])
        want[f] = open(shot, "rb").read() if os.path.exists(shot) else None
    check(all(want.values()), "the assembly demo (%s) runs" % asm_demo)

    for name in names:
        cc = COMPILERS[name]
        for level in ("-O0", "-O2"):
            for prog, opts, stdin, expect in PROGRAMS:
                what = "%s %s %s" % (name, level, prog)
                r88, err = build(cc, os.path.join(HERE, "c", prog), [level] + opts,
                                 os.path.join(work, "%s%s-%s" % (name, level, prog[:-2])))
                if r88 is None:
                    check(False, "%s builds: %s" % (what, err))
                    continue
                rc, out, _ = run([EMU, "--headless", "--no-save", "--semihost",
                                  "--frames", "600", r88], stdin)
                check(rc == 0 and out == expect,
                      "%s prints %r and exits with 0, not %r and %s" % (what, expect, out, rc))
            r88, err = build(cc, os.path.join(REPO, "examples", "hello.c"), [level],
                             os.path.join(work, "%s%s-demo" % (name, level)))
            if r88 is None:
                check(False, "%s %s examples/hello.c builds: %s" % (name, level, err))
                continue
            for f in DEMO_FRAMES:
                shot = os.path.join(work, "%s%s-demo-%d.ppm" % (name, level, f))
                run([EMU, "--headless", "--no-save", "--frames", str(f), "--screenshot", shot]
                    + DEMO_EVENTS + [r88])
                got = open(shot, "rb").read() if os.path.exists(shot) else None
                check(got is not None and got == want[f],
                      "%s %s examples/hello.c draws frame %d as demo/hello.asm does"
                      % (name, level, f))
    print("%d passed, %d failed" % (passed, failed))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
