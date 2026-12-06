#!/usr/bin/env python3
"""Link tests: build libmisterocket.a with GNU as and ar, link a program
against it with ld and bsp/misterocket/misterocket.ld, make a .R88 file
with objcopy, and run it on mremu with --semihost.

    python3 tests/link/test_link.py [--tools DIR] [--misterocket DIR]

DIR is as for tests/encoding/test_encoding.py.
"""

import argparse
import glob
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WORKSPACE = os.path.dirname(REPO)
LIB = os.path.join(REPO, "sdk-glue", "libmisterocket")
SCRIPT = os.path.join(REPO, "bsp", "misterocket", "misterocket.ld")

failures = []
passed = 0


def check(cond, what):
    global passed
    if cond:
        passed += 1
    else:
        failures.append(what)
        print("FAIL:", what)


def run(cmd, **kw):
    r = subprocess.run(cmd, capture_output=True, text=True, **kw)
    return r.returncode, r.stdout, r.stderr.strip()


def tools(d):
    def pick(installed, built):
        a, b = os.path.join(d, installed), os.path.join(d, built)
        return a if os.path.exists(a) else b
    return {"as": pick("r88-elf-as", "gas/as-new"), "ld": pick("r88-elf-ld", "ld/ld-new"),
            "ar": pick("r88-elf-ar", "binutils/ar"), "objcopy": pick("r88-elf-objcopy", "binutils/objcopy"),
            "nm": pick("r88-elf-nm", "binutils/nm-new")}


def build_library(t, work):
    """libmisterocket.a from the generated sources and the wrappers, and
    entry.o, which the program links explicitly (it defines no symbol)."""
    objs = []
    sources = sorted(glob.glob(os.path.join(LIB, "*.s"))) + \
        sorted(glob.glob(os.path.join(REPO, "sdk-glue", "wrappers", "*.s")))
    bad = []
    for src in sources:
        o = os.path.join(work, os.path.basename(src)[:-2] + ".o")
        rc, _, err = run([t["as"], "-I", LIB, "-o", o, src])
        if rc:
            bad.append("%s: %s" % (os.path.basename(src), err.splitlines()[-1] if err else "?"))
        elif not src.endswith("entry.s"):
            objs.append(o)
    check(not bad, "every libmisterocket source assembles (%d files): %s" % (len(sources), "; ".join(bad[:3])))
    lib = os.path.join(work, "libmisterocket.a")
    rc, _, err = run([t["ar"], "rcs", lib] + objs)
    check(rc == 0, "ar builds libmisterocket.a: " + err)
    return lib, os.path.join(work, "entry.o")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--tools", default=os.path.join(WORKSPACE, "r88-build", "binutils"))
    ap.add_argument("--misterocket", default=os.path.join(WORKSPACE, "misterocket"))
    args = ap.parse_args()
    t = tools(args.tools)
    emu = os.path.join(args.misterocket, "emu", "mremu")
    if not os.path.exists(emu):
        subprocess.run(["make", "-C", os.path.dirname(emu)], check=True, capture_output=True)

    work = tempfile.mkdtemp(prefix="r88link-")
    lib, entry = build_library(t, work)

    prog = os.path.join(work, "sdk_semihost")
    rc, _, err = run([t["as"], "-I", LIB, "-o", prog + ".o", os.path.join(HERE, "sdk_semihost.s")])
    check(rc == 0, "the test program assembles: " + err)
    rc, _, err = run([t["ld"], "-T", SCRIPT, "-o", prog + ".elf", entry, prog + ".o", lib])
    check(rc == 0, "ld links it against libmisterocket.a: " + err)
    rc, _, err = run([t["objcopy"], "-O", "binary", prog + ".elf", prog + ".R88"])
    check(rc == 0, "objcopy makes a .R88 file: " + err)
    if rc:
        return finish()

    image = open(prog + ".R88", "rb").read()
    rc, out, _ = run([t["nm"], prog + ".elf"])
    syms = {}
    for line in out.splitlines():
        f = line.split()
        if len(f) == 3:
            syms[f[2]] = int(f[0], 16)
    start = syms.get("_sdk_start")
    check(image[:3] == bytes([0x45, start & 0xFF, start >> 8]) if start is not None else False,
          "the .R88 file starts with the jump to _sdk_start at $0000")
    check("mul16" in syms and "div16" in syms and "text_print" not in syms,
          "ld takes only the library members the program uses")

    rc, out, err = run([emu, "--headless", "--no-save", "--semihost", "--frames", "120", prog + ".R88"])
    check(out == "ok\n", "the program prints ok on mremu (got %r)" % out)
    check(rc == 0, "it exits with code 0 (got %d)" % rc)
    return finish()


def finish():
    print("%d passed, %d failed" % (passed, len(failures)))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
