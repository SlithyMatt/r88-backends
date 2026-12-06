#!/usr/bin/env python3
"""Check the SDK conversion.

    python3 sdk-glue/tools/test_conversion.py [--misterocket DIR]

1. The generated libmisterocket sources are up to date with the SDK.
2. Expressions: random expressions in r88asm syntax keep their values when
   converted to GNU as syntax and read back with GNU as's precedence.
3. Every program that uses the SDK (the demos, Klondike, the SDK's own test
   program and the template) assembles to exactly the same bytes with the
   original SDK and with the SDK rebuilt from the converted sources by
   gas2r88.py, which reads them the way GNU as would.
4. The C wrappers, turned back into r88asm, run on the emulator and give
   the right results (sdk-glue/tests/wrappers_test.asm).

Needs the misterocket repository (by default beside this one) with its
r88asm and emulator; they are built if they aren't.
"""

import argparse
import os
import random
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
GLUE = os.path.dirname(HERE)
REPO = os.path.dirname(GLUE)
sys.path.insert(0, HERE)
import r88expr as X  # noqa: E402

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
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


# ---------------------------------------------------------------------------
def test_up_to_date(sdk):
    r = run([sys.executable, os.path.join(HERE, "convert_sdk.py"), "--sdk", sdk, "--check"])
    check(r.returncode == 0, "libmisterocket is up to date with the SDK: " + (r.stderr or r.stdout).strip())


# ---------------------------------------------------------------------------
OPS = ["||", "&&", "==", "!=", "<", ">", "<=", ">=", "|", "^", "&", "<<", ">>", "+", "-", "*", "/"]


def random_expr(rng, depth=0):
    if depth > 3 or rng.random() < 0.3:
        r = rng.random()
        if r < 0.4:
            return rng.choice(["a", "b", "c"])
        if r < 0.6:
            return "$%X" % rng.randrange(1, 0x1000)
        if r < 0.7:
            return "%" + format(rng.randrange(1, 256), "08b")
        if r < 0.8:
            return "'%s'" % rng.choice("AZ09 ?")
        return str(rng.randrange(1, 300))
    r = rng.random()
    if r < 0.1:
        return "~" + random_expr(rng, depth + 1)
    if r < 0.15:
        return "-" + random_expr(rng, depth + 1)
    if r < 0.25:
        return "(" + random_expr(rng, depth + 1) + ")" + rng.choice([".low", ".high"])
    if r < 0.35:
        return "(" + random_expr(rng, depth + 1) + ")"
    op = rng.choice(OPS)
    return random_expr(rng, depth + 1) + " " + op + " " + random_expr(rng, depth + 1)


def test_expressions():
    rng = random.Random(88)
    symbols = {"a": 0x1234, "b": 7, "c": 0xFF00}
    bad = 0
    for _ in range(5000):
        text = random_expr(rng)
        tree = X.parse(text, X.R88ASM)
        if X.uses_truth_value(tree):
            continue
        gas = X.emit_gas(tree)
        back = X.parse(gas, X.GAS)
        try:
            want = X.evaluate(tree, symbols)
            got = X.evaluate(back, symbols, dialect=X.GAS)
        except (OverflowError, ValueError, MemoryError):
            continue
        truth = (tree[0] == "bin" and (tree[1] in X.COMPARISONS or tree[1] in X.LOGICAL)) or \
            (tree[0] == "un" and tree[1] == "!")
        if truth:
            # Only in .if, where just true or false matters
            want, got = bool(want), bool(got)
        if want != got:
            bad += 1
            if bad <= 5:
                print("  %s -> %s: %r, but %r" % (text, gas, want, got))
    check(bad == 0, "expressions keep their values in GNU as syntax (%d differ)" % bad)


# ---------------------------------------------------------------------------
def tools(mr):
    asm_dir = os.path.join(mr, "rtl", "rocket88", "tools", "r88asm")
    asm = os.path.join(asm_dir, "r88asm")
    emu = os.path.join(mr, "emu", "mremu")
    if not os.path.exists(asm):
        subprocess.run(["make", "-C", asm_dir], check=True, capture_output=True)
    if not os.path.exists(emu):
        subprocess.run(["make", "-C", os.path.join(mr, "emu")], check=True, capture_output=True)
    return asm, emu


def programs(mr, work):
    """Copies of the programs that use the SDK, away from the SDK directory
    (so that .include "sdk.inc" can only come from -I)."""
    out = []
    demo = os.path.join(work, "demo")
    shutil.copytree(os.path.join(mr, "demo"), demo)
    for f in sorted(os.listdir(demo)):
        if f.endswith(".asm") and f != "bringup.asm":
            out.append(os.path.join(demo, f))
    kl = os.path.join(work, "klondike")
    shutil.copytree(os.path.join(mr, "examples", "klondike"), kl)
    out.append(os.path.join(kl, "klondike.asm"))
    other = os.path.join(work, "other")
    os.makedirs(other)
    for f in ("template.asm", os.path.join("tests", "sdk_test.asm")):
        dst = os.path.join(other, os.path.basename(f))
        shutil.copy(os.path.join(mr, "sdk", f), dst)
        out.append(dst)
    return out


def test_roundtrip(mr, sdk, asm, work):
    lib = os.path.join(work, "lib")
    rt = os.path.join(work, "sdk_rt")
    r = run([sys.executable, os.path.join(HERE, "convert_sdk.py"), "--sdk", sdk, "--out", lib])
    check(r.returncode == 0, "convert_sdk runs: " + r.stderr.strip())
    r = run([sys.executable, os.path.join(HERE, "gas2r88.py"), "--lib", os.path.join(lib, "libmisterocket"),
             "--out", rt])
    check(r.returncode == 0, "gas2r88 runs: " + r.stderr.strip())
    if r.returncode:
        return
    for prog in programs(mr, os.path.join(work, "progs")):
        name = os.path.relpath(prog, work)
        outs = []
        for tag, inc in (("orig", sdk), ("conv", rt)):
            o = prog + "." + tag + ".bin"
            r = run([asm, "-I", inc, "-o", o, prog], cwd=os.path.dirname(prog))
            outs.append(open(o, "rb").read() if r.returncode == 0 else None)
            if r.returncode:
                print("  %s with the %s SDK: %s" % (name, tag, r.stderr.strip()[:500]))
        check(outs[0] is not None and outs[0] == outs[1],
              "%s: the same %s bytes with the converted SDK" % (name, len(outs[0] or b"")))


# ---------------------------------------------------------------------------
def test_wrappers(mr, sdk, asm, emu, work):
    """Assemble the wrappers (turned back into r88asm) with a test program,
    run it, and read the results it leaves in Save RAM."""
    wdir = os.path.join(work, "wrappers")
    os.makedirs(wdir)
    lib = os.path.join(GLUE, "libmisterocket")
    parts = []
    for f in sorted(os.listdir(os.path.join(GLUE, "wrappers"))):
        if f.endswith(".s"):
            r = run([sys.executable, os.path.join(HERE, "gas2r88.py"), "--lib", lib,
                     "--file", os.path.join(GLUE, "wrappers", f)])
            check(r.returncode == 0, "wrapper %s turns back into r88asm: %s" % (f, r.stderr.strip()))
            parts.append(r.stdout)
    with open(os.path.join(wdir, "wrappers.asm"), "w") as fo:
        fo.write("".join(parts))
    test = os.path.join(wdir, "wrappers_test.asm")
    shutil.copy(os.path.join(GLUE, "tests", "wrappers_test.asm"), test)
    binf = os.path.join(wdir, "wrappers_test.R88")
    r = run([asm, "-I", sdk, "-I", wdir, "-o", binf, test], cwd=wdir)
    check(r.returncode == 0, "wrappers_test assembles: " + r.stderr.strip())
    if r.returncode:
        return
    sav = os.path.join(wdir, "wrappers_test.sav")
    r = run([emu, "--headless", "--frames", "30", "--save", sav, binf])
    check(r.returncode == 0, "wrappers_test runs: " + (r.stderr or r.stdout).strip()[:300])
    data = open(sav, "rb").read() if os.path.exists(sav) else b""
    expect = {
        0: (0x52, "the test ran to the end"),
        1: (1, "save_check_ok gives true for a signature that matches"),
        2: (0, "save_check_ok gives false for one that doesn't"),
        3: (100 // 7, "div8_qr's quotient"),
        4: (100 % 7, "div8_qr's remainder"),
        5: (200, "div8_qr with divisor 0 gives the dividend"),
        6: (0, "div8_qr with divisor 0 gives remainder 0"),
        7: (1, "disk_wait_ok gives true when no command failed"),
        8: (0, "disk_read_ok gives false with no data disk mounted"),
        9: (0x5A, "the wrappers keep R8"),
    }
    for off, (want, what) in sorted(expect.items()):
        got = data[0x100 + off] if len(data) > 0x100 + off else None
        check(got == want, "%s (want %r, got %r)" % (what, want, got))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--misterocket", default=os.path.join(os.path.dirname(REPO), "misterocket"))
    args = ap.parse_args()
    mr = os.path.abspath(args.misterocket)
    sdk = os.path.join(mr, "sdk")
    asm, emu = tools(mr)
    work = tempfile.mkdtemp(prefix="sdkconv-")
    try:
        test_up_to_date(sdk)
        test_expressions()
        test_roundtrip(mr, sdk, asm, work)
        test_wrappers(mr, sdk, asm, emu, work)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    print("%d passed, %d failed" % (passed, len(failures)))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
