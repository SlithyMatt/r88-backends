#!/usr/bin/env python3
"""LLVM MC layer tests (milestone M3a): llvm-mc must assemble exactly as
GNU as does, and its objects must link with gas's.

    python3 tests/mc/test_mc.py [--llvm DIR] [--tools DIR] [--r88asm PATH]
                                [--misterocket DIR]

DIR for --llvm is an LLVM build directory with the R88 target (bin/llvm-mc,
bin/llvm-objdump); by default ../r88-build/llvm beside this repository.
The others are as for tests/encoding/test_encoding.py and tests/link.

  - golden.s: the same bytes as gas and r88asm, and the same relocations
    as gas
  - every libmisterocket source, the wrappers and tests/link's programs:
    the same section contents, relocations and symbols as gas
  - every ELF v0 relocation (tests/elf's fields)
  - libmisterocket assembled by llvm-mc, linked by GNU ld with programs
    assembled by gas, runs on mremu
  - llvm-objdump's disassembly assembles back to the same bytes, and the
    undocumented NOPs disassemble as .byte
  - the assembler's errors
"""

import argparse
import glob
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WORKSPACE = os.path.dirname(REPO)
LIB = os.path.join(REPO, "sdk-glue", "libmisterocket")
sys.path.insert(0, os.path.join(REPO, "tests", "elf"))
sys.path.insert(0, os.path.join(REPO, "tests", "encoding"))
import test_elf      # noqa: E402  (FIELDS, SYMS)
import test_encoding  # noqa: E402  (opcodes)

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


def tools(binutils, llvm):
    def pick(installed, built):
        a, b = os.path.join(binutils, installed), os.path.join(binutils, built)
        for c in (a, a + ".exe"):   # a Windows build has .exe, and libtool's wrappers need it named
            if os.path.exists(c):
                return c
        return b + ".exe" if os.path.exists(b + ".exe") else b
    return {"as": pick("r88-elf-as", "gas/as-new"), "ld": pick("r88-elf-ld", "ld/ld-new"),
            "ar": pick("r88-elf-ar", "binutils/ar"),
            "objcopy": pick("r88-elf-objcopy", "binutils/objcopy"),
            "readelf": pick("r88-elf-readelf", "binutils/readelf"),
            "nm": pick("r88-elf-nm", "binutils/nm-new"),
            "mc": os.path.join(llvm, "bin", "llvm-mc"),
            "objdump": os.path.join(llvm, "bin", "llvm-objdump")}


def gas(t, src, obj, *opts):
    return run([t["as"], "-I", LIB, "-o", obj, src] + list(opts))


def mc(t, src, obj, *opts):
    return run([t["mc"], "-triple", "r88", "-filetype=obj", "-I", LIB, "-o", obj, src] + list(opts))


def relocs(t, obj):
    """Each relocation: section, offset, type, symbol and addend, sorted."""
    _, out, _ = run([t["readelf"], "-r", "-W", obj])
    rows, sec = [], None
    for line in out.splitlines():
        m = re.match(r"Relocation section '(\S+)'", line)
        if m:
            sec = m.group(1)
            continue
        f = line.split()
        if len(f) >= 3 and re.match(r"[0-9a-f]{8}$", f[0]):
            rows.append((sec, f[0], f[2], " ".join(f[4:])))
    return sorted(rows)


def section_names(t, obj):
    _, out, _ = run([t["readelf"], "-S", "-W", obj])
    return {m.group(1): m.group(2) for m in re.finditer(r"^\s*\[\s*(\d+)\]\s+(\S+)", out, re.M)}


def symbols(t, obj):
    """Named symbols other than sections and files: value, size, type,
    binding, visibility, section (by name, since the two number them
    differently) and name."""
    names = section_names(t, obj)
    _, out, _ = run([t["readelf"], "-s", "-W", obj])
    rows = []
    for line in out.splitlines():
        f = line.split()
        if len(f) == 8 and f[0].endswith(":") and f[0] != "Num:" and f[3] not in ("SECTION", "FILE"):
            rows.append(tuple(f[1:6]) + (names.get(f[6], f[6]), f[7]))
    return sorted(rows)


def contents(t, obj):
    """Each section with contents, by name: its bytes. (gas always makes
    .data, empty or not.)"""
    _, out, _ = run([t["readelf"], "-S", "-W", obj])
    out_secs = {}
    for line in out.splitlines():
        m = re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+PROGBITS\s", line)
        if m:
            name = m.group(1)
            b = obj + "." + name.replace("/", "_") + ".bin"
            run([t["objcopy"], "-O", "binary", "-j", name, obj, b])
            data = open(b, "rb").read() if os.path.exists(b) else b""
            if data:
                out_secs[name] = data
    return out_secs


def same_object(t, src, work, name, *opts):
    """Assemble SRC with both; check the objects agree. The llvm-mc object."""
    g, l = os.path.join(work, name + ".gas.o"), os.path.join(work, name + ".mc.o")
    rc, _, err = gas(t, src, g, *opts)
    if rc:
        check(False, "%s: gas assembles it: %s" % (name, err))
        return None
    rc, _, err = mc(t, src, l, *opts)
    check(rc == 0, "%s: llvm-mc assembles it: %s" % (name, err[:300]))
    if rc:
        return None
    bad = []
    if contents(t, g) != contents(t, l):
        bad.append("section contents")
    if relocs(t, g) != relocs(t, l):
        bad.append("relocations")
        for d in sorted(set(relocs(t, g)) ^ set(relocs(t, l)))[:4]:
            print("  %s %s" % ("gas" if d in relocs(t, g) else "llvm-mc", d))
    if symbols(t, g) != symbols(t, l):
        bad.append("symbols")
    check(not bad, "%s: llvm-mc's object is gas's (differ: %s)" % (name, ", ".join(bad)))
    return l


def linked_text(t, obj, work, name):
    e, b = os.path.join(work, name + ".elf"), os.path.join(work, name + ".bin")
    rc, _, err = run([t["ld"], "-Ttext=0", "-e", "0", "-o", e, obj])
    if rc:
        return None, err
    run([t["objcopy"], "-O", "binary", "-j", ".text", e, b])
    return open(b, "rb").read(), e


def test_golden(t, r88asm, work):
    src = test_encoding.GOLDEN
    obj = same_object(t, src, work, "golden")
    if obj is None:
        return None
    got, elf = linked_text(t, obj, work, "golden.mc")
    ref = os.path.join(work, "r88asm.bin")
    rc, _, err = run([r88asm, "-o", ref, src])
    check(rc == 0 and got == open(ref, "rb").read(),
          "golden.s: llvm-mc's bytes, linked, are r88asm's (%s)" % (err or "%d bytes" % len(got or b"")))
    return got, elf


def disassembly_source(t, elf):
    """llvm-objdump -d turned back into assembly: branch targets become
    labels at those addresses."""
    _, out, _ = run([t["objdump"], "-d", "--no-show-raw-insn", elf])
    rel = {mn for _, mn, operand, _ in test_encoding.opcodes() if operand == "rel8"}
    lines = []
    for line in out.splitlines():
        m = re.match(r"\s*([0-9a-f]+):\s+(.*)$", line)
        if not m:
            continue
        insn = re.sub(r"\s*<[^>]*>", "", m.group(2)).strip()
        mn = insn.split()[0] if insn else ""
        if mn in rel:
            insn = "%s .La%x" % (mn, int(insn.split("$")[1], 16))
        lines.append(".La%x:\t%s" % (int(m.group(1), 16), insn))
    return "\n".join(lines) + "\n"


def test_disassembler(t, work, golden):
    got, elf = golden
    dis = os.path.join(work, "dis.s")
    with open(dis, "w") as f:
        f.write(disassembly_source(t, elf))
    o = os.path.join(work, "dis.o")
    rc, _, err = mc(t, dis, o)
    check(rc == 0, "llvm-objdump's disassembly assembles: " + err[:300])
    if rc == 0:
        back, _ = linked_text(t, o, work, "dis")
        check(back == got, "llvm-objdump's disassembly assembles back to the same bytes")

    # The undocumented NOPs, and opcodes cut short at the end
    rc, out, err = run([t["mc"], "-triple", "r88", "--disassemble"],
                       input="0x01 0x04 0x99 0x05 0x34 0x12 0xff 0x14\n")
    shown = [l.strip() for l in out.splitlines() if l.strip() and not l.strip().startswith(".text")]
    check(shown == [".byte\t$01\t; nop", ".byte\t$04, $99\t; nop", ".byte\t$05, $34, $12\t; nop",
                    ".byte\t$FF\t; nop"] and "invalid instruction encoding" in err,
          "the undocumented NOPs disassemble as .byte, and a cut-off one is refused (got %r, %r)" % (
              shown, err[-80:]))


def test_fields(t, work):
    """Every relocation tests/elf checks: the same relocations as gas, and
    ld writes the same bytes"""
    src = os.path.join(work, "fields.s")
    lines = []
    for i, (line, _, _) in enumerate(test_elf.FIELDS):
        lines += ["\t.section .text.f%02d,\"ax\"" % i, line]
    lines += ["\t.section .text.zb,\"ax\"", "\t.fill 0x40, 1, 0", "there:\tnop", ""]
    with open(src, "w") as f:
        f.write("\n".join(lines))
    l = same_object(t, src, work, "fields")
    if l is None:
        return
    images = []
    for k in ("gas", "mc"):
        e = os.path.join(work, "fields.%s.elf" % k)
        rc, _, err = run([t["ld"], "-Ttext=0", "-e", "0", "-o", e, os.path.join(work, "fields.%s.o" % k)]
                         + test_elf.SYMS)
        b = e + ".bin"
        run([t["objcopy"], "-O", "binary", "-j", ".text", e, b])
        images.append(open(b, "rb").read() if rc == 0 else err)
    check(images[0] == images[1], "every ELF v0 relocation from llvm-mc links as gas's does")


def test_sources(t, work):
    sources = sorted(glob.glob(os.path.join(LIB, "*.s"))) + \
        sorted(glob.glob(os.path.join(REPO, "sdk-glue", "wrappers", "*.s"))) + \
        sorted(glob.glob(os.path.join(REPO, "tests", "link", "*.s")))
    objs = {}
    for src in sources:
        name = os.path.basename(src)[:-2]
        o = same_object(t, src, work, name)
        if o:
            objs[name] = o
    return objs


def test_interop(t, work, misterocket, objs):
    """libmisterocket from llvm-mc, the programs from gas, linked by ld"""
    emu = os.path.join(misterocket, "emu", "mremu")
    if not os.path.exists(emu):
        subprocess.run(["make", "-C", os.path.dirname(emu)], capture_output=True)
    lib = os.path.join(work, "libmisterocket-mc.a")
    members = [o for n, o in objs.items() if n not in ("entry", "sdk_semihost", "banked")]
    rc, _, err = run([t["ar"], "rcs", lib] + members)
    check(rc == 0, "ar builds libmisterocket.a from llvm-mc's objects: " + err)
    for name, script, frames in (
            ("sdk_semihost", os.path.join(REPO, "bsp", "misterocket", "misterocket.ld"), 120),
            ("banked", os.path.join(REPO, "tests", "link", "banked.ld"), 6000)):
        prog = os.path.join(work, name + ".interop")
        ok = "entry" in objs
        if ok:
            rc, _, err = run([t["ld"], "-T", script, "-o", prog + ".elf", objs["entry"],
                              os.path.join(work, name + ".gas.o"), lib])
            ok = rc == 0
            check(ok, "ld links gas's %s.o with llvm-mc's library: %s" % (name, err))
        if not ok:
            continue
        run([t["objcopy"], "-O", "binary", prog + ".elf", prog + ".R88"])
        rc, out, _ = run([emu, "--headless", "--no-save", "--semihost", "--frames", str(frames),
                          prog + ".R88"])
        check(out == "ok\n" and rc == 0,
              "%s with llvm-mc's library runs on mremu (got %r, exit %d)" % (name, out, rc))


# Each source, and the error llvm-mc must give for it
ERRORS = [
    ("\tlda #256\n", "value doesn't fit in a byte"),
    ("\tlda #-129\n", "value doesn't fit in a byte"),
    ("\tlda $10000\n", "value doesn't fit in 16 bits"),
    ("\tjpnz far\n\t.fill 200, 1, 0\nfar:\n", "out of range"),
    ("\tfrob\n", "unknown instruction"),
    ("\tinc #1\n", "can't take that operand"),
    ("\tlda #1, b\n", "unexpected token"),
    ("\tlda #lo(hi(x))\n", "only lo(page(x)) and hi(page(x)) can nest"),
    ("\t.byte 256\n", "out of range"),
]


def test_errors(t, work):
    for i, (src, msg) in enumerate(ERRORS):
        s = os.path.join(work, "err%d.s" % i)
        with open(s, "w") as f:
            f.write(src)
        rc, _, err = mc(t, s, os.path.join(work, "err%d.o" % i))
        check(rc != 0 and msg in err, "llvm-mc refuses %r: %s (got %r)" % (
            src.strip(), msg, err.splitlines()[0] if err else ""))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--llvm", default=os.path.join(WORKSPACE, "r88-build", "llvm"))
    ap.add_argument("--tools", default=os.path.join(WORKSPACE, "r88-build", "binutils"))
    ap.add_argument("--r88asm", default=os.path.join(WORKSPACE, "rocket88", "tools", "r88asm", "r88asm"))
    ap.add_argument("--misterocket", default=os.path.join(WORKSPACE, "misterocket"))
    args = ap.parse_args()
    t = tools(args.tools, args.llvm)
    work = tempfile.mkdtemp(prefix="r88mc-")

    golden = test_golden(t, args.r88asm, work)
    if golden:
        test_disassembler(t, work, golden)
    test_fields(t, work)
    objs = test_sources(t, work)
    test_interop(t, work, args.misterocket, objs)
    test_errors(t, work)
    print("%d passed, %d failed" % (passed, len(failures)))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
