#!/usr/bin/env python3
"""Link tests: build libmisterocket.a with GNU as and ar, link a program
against it with ld and bsp/misterocket/misterocket.ld, make a .R88 file
with objcopy, and run it on mremu with --semihost. Then the same for a
program with two code banks (banked.s, banked.ld), which calls into them
through ld's bank stubs; and the references into banks that ld must
refuse.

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
BANKED = os.path.join(HERE, "banked.ld")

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
        for c in (a, a + ".exe"):   # a Windows build has .exe, and libtool's wrappers need it named
            if os.path.exists(c):
                return c
        return b + ".exe" if os.path.exists(b + ".exe") else b
    return {"as": pick("r88-elf-as", "gas/as-new"), "ld": pick("r88-elf-ld", "ld/ld-new"),
            "ar": pick("r88-elf-ar", "binutils/ar"), "objcopy": pick("r88-elf-objcopy", "binutils/objcopy"),
            "nm": pick("r88-elf-nm", "binutils/nm-new")}


def build_library(t, work):
    """libmisterocket.a from the generated sources, the wrappers and the C
    glue, and entry.o, which the program links explicitly (it defines no
    symbol)."""
    objs = []
    sources = sorted(glob.glob(os.path.join(LIB, "*.s"))) + \
        sorted(glob.glob(os.path.join(REPO, "sdk-glue", "wrappers", "*.s"))) + \
        sorted(glob.glob(os.path.join(REPO, "sdk-glue", "glue", "*.s")))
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


def symbols(t, elf):
    rc, out, _ = run([t["nm"], elf])
    syms = {}
    for line in out.splitlines():
        f = line.split()
        if len(f) == 3:
            syms[f[2]] = int(f[0], 16)
    return syms


def link_and_run(t, emu, work, name, script, objs, frames):
    """Assemble tests/link/NAME.s, link it, run it; the symbols, mremu's
    output and its exit code (None if a step failed)."""
    prog = os.path.join(work, name)
    rc, _, err = run([t["as"], "-I", LIB, "-o", prog + ".o", os.path.join(HERE, name + ".s")])
    check(rc == 0, "%s.s assembles: %s" % (name, err))
    rc, _, err = run([t["ld"], "-T", script, "-o", prog + ".elf", objs[0], prog + ".o"] + objs[1:])
    check(rc == 0, "ld links %s: %s" % (name, err))
    rc2, _, err = run([t["objcopy"], "-O", "binary", prog + ".elf", prog + ".R88"])
    check(rc2 == 0, "objcopy makes %s.R88: %s" % (name, err))
    if rc or rc2:
        return None
    rc, out, _ = run([emu, "--headless", "--no-save", "--semihost", "--frames", str(frames),
                      prog + ".R88"])
    return symbols(t, prog + ".elf"), open(prog + ".R88", "rb").read(), out, rc


# References into banks that ld must refuse, and the message each gets
BANK_ERRORS = [
    ("a relative branch from one bank into another",
     "\t.section .text.bank8.f,\"ax\"\n\t.type f8, @function\nf8:\tjpnz f9\n\trts\n"
     "\t.section .text.bank9.f,\"ax\"\n\t.type f9, @function\nf9:\trts\n",
     "f9 is in the code bank .bank9, so it can only be reached by a relative branch from that bank"),
    ("a relative branch from a bank out of it",
     "\t.section .text.main,\"ax\"\nmain:\trts\n"
     "\t.section .text.bank8.f,\"ax\"\n\t.type f8, @function\nf8:\tjpnz main\n",
     "a relative branch in the code bank .bank8 can't reach .text.main+0, outside it"),
    ("data in a bank, addressed from outside it",
     "\t.section .text.main,\"ax\"\nmain:\tlda table8\n\trts\n"
     "\t.section .text.bank8.t,\"ax\"\ntable8:\t.byte 1\n",
     ".text.bank8.t+0 is in the code bank .bank8, so it can only be addressed (except as a function) from that bank"),
]


def bank_errors(t, work):
    no_select = os.path.join(work, "no_select.ld")
    with open(no_select, "w") as f:
        f.write("".join(l for l in open(BANKED) if not l.startswith("__bank_select")))
    cases = BANK_ERRORS + [
        ("a call into a bank when the script defines no __bank_select",
         "\t.section .text.main,\"ax\"\nmain:\tjsr f8\n\trts\n"
         "\t.section .text.bank8.f,\"ax\"\n\t.type f8, @function\nf8:\trts\n",
         "calls into code banks need __bank_select and __bank_select_width")]
    for i, (what, src, msg) in enumerate(cases):
        base = os.path.join(work, "err%d" % i)
        with open(base + ".s", "w") as f:
            f.write(src)
        rc, _, err = run([t["as"], "-o", base + ".o", base + ".s"])
        check(rc == 0, "error case %d assembles: %s" % (i, err))
        script = no_select if "__bank_select" in what else BANKED
        rc, _, err = run([t["ld"], "-T", script, "-o", base + ".elf", base + ".o"])
        check(rc != 0 and msg in err, "ld refuses %s (got %r)" % (what, err))


def debug_refs(t, work):
    """DWARF code addresses use LMA, while normal references use VMA."""
    base = os.path.join(work, "debug")
    with open(base + ".s", "w") as f:
        f.write("\t.section .text.main,\"ax\"\nmain:\trts\n"
                "\t.section .text.bank8.f,\"ax\"\n\t.type f8, @function\nf8:\trts\n"
                "table8:\t.byte 1\n"
                "\t.section .debug_info,\"\",@progbits\n\t.4byte f8\n\t.4byte table8\n"
                "\t.section .debug_frame,\"\",@progbits\n\t.4byte f8\n"
                "\t.section .debug_line,\"\",@progbits\n\t.4byte f8\n\t.4byte table8\n")
    rc, _, err = run([t["as"], "-o", base + ".o", base + ".s"])
    check(rc == 0, "debug.s assembles: " + err)
    rc, _, err = run([t["ld"], "-T", BANKED, "-o", base + ".elf", base + ".o"])
    check(rc == 0, "ld links debugging information that refers into a bank: " + err)
    if rc:
        return
    rc, _, err = run([t["objcopy"], "--dump-section", ".debug_info=" + base + ".info",
                      "--dump-section", ".debug_frame=" + base + ".frame",
                      "--dump-section", ".debug_line=" + base + ".line",
                      base + ".elf", base + ".tmp"])
    check(rc == 0, "objcopy dumps DWARF sections: " + err)
    info = open(base + ".info", "rb").read() if rc == 0 else b""
    frame = open(base + ".frame", "rb").read() if rc == 0 else b""
    line = open(base + ".line", "rb").read() if rc == 0 else b""
    syms = symbols(t, base + ".elf")
    vma = [syms.get("f8"), syms.get("table8")]
    line_lma = ([0x10000 + value - 0xA000 for value in vma]
                if all(value is not None for value in vma) else [])
    got_info = [int.from_bytes(info[i:i + 4], "little") for i in (0, 4)] \
        if len(info) >= 8 else []
    got_frame = int.from_bytes(frame[:4], "little") if len(frame) >= 4 else None
    got_lma = [int.from_bytes(line[i:i + 4], "little") for i in (0, 4)] \
        if len(line) >= 8 else []
    check(bool(line_lma) and got_info == line_lma and got_frame == line_lma[0]
          and got_lma == line_lma and line_lma[0] == 0x10000,
          "DWARF code addresses use unique bank LMAs "
          "(info %r, frame %r, line %r; want %r)"
          % (got_info, got_frame, got_lma, line_lma))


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

    r = link_and_run(t, emu, work, "sdk_semihost", SCRIPT, [entry, lib], 120)
    if r is None:
        return finish()
    syms, image, out, rc = r
    start = syms.get("_sdk_start")
    check(image[:3] == bytes([0x45, start & 0xFF, start >> 8]) if start is not None else False,
          "the .R88 file starts with the jump to _sdk_start at $0000")
    check("mul16" in syms and "div16" in syms and "text_print" not in syms,
          "ld takes only the library members the program uses")
    check(out == "ok\n", "the program prints ok on mremu (got %r)" % out)
    check(rc == 0, "it exits with code 0 (got %d)" % rc)

    r = link_and_run(t, emu, work, "banked", BANKED, [entry, lib], 6000)
    if r is not None:
        syms, image, out, rc = r
        stubs = sorted(n[len("__bank_stub_"):] for n in syms if n.startswith("__bank_stub_"))
        check(stubs == ["b8_count", "b8_mix", "b8_outer", "b9_double", "b9_inc_a"],
              "ld makes a stub for each banked function called or addressed from outside "
              "its bank, and none for b8_inc_bc (got %r)" % stubs)
        check(len(image) == 0x12000 + 5 and image[0x10000:0x10002] == bytes([0x84, 0x01]),
              "the banks are at their SDRAM addresses in the .R88 file")
        check(out == "ok\n", "the banked program prints ok on mremu (got %r)" % out)
        check(rc == 0, "it exits with code 0 (got %d; see banked.s)" % rc)
    bank_errors(t, work)
    debug_refs(t, work)
    return finish()


def finish():
    print("%d passed, %d failed" % (passed, len(failures)))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
