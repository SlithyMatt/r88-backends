#!/usr/bin/env python3
"""ELF v0 conformance: the header, every relocation's number, value and
range check, and the e_flags rules, as docs/ELF.md defines them, checked
against GNU as and ld.

    python3 tests/elf/test_elf.py [--tools DIR]

DIR is as for tests/encoding/test_encoding.py. (Bank stubs and PAGE()
of banked code are tested by tests/link and tests/bank.)
"""

import argparse
import os
import re
import struct
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WORKSPACE = os.path.dirname(REPO)

failures = []
passed = 0


def check(cond, what):
    global passed
    if cond:
        passed += 1
    else:
        failures.append(what)
        print("FAIL:", what)


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    return r.returncode, r.stdout, r.stderr.strip()


def tools(d):
    def pick(installed, built):
        a, b = os.path.join(d, installed), os.path.join(d, built)
        for c in (a, a + ".exe"):   # a Windows build has .exe, and libtool's wrappers need it named
            if os.path.exists(c):
                return c
        return b + ".exe" if os.path.exists(b + ".exe") else b
    return {"as": pick("r88-elf-as", "gas/as-new"), "ld": pick("r88-elf-ld", "ld/ld-new"),
            "objcopy": pick("r88-elf-objcopy", "binutils/objcopy"),
            "readelf": pick("r88-elf-readelf", "binutils/readelf")}


# Each field, what gas must make for it, and the bytes ld must write.
# t = $1234, far = $14000 (PAGE: page $0A with base 0 and shift 13),
# small = $7F, neg = -1; there is a label $40 bytes into the last section.
FIELDS = [
    ("\t.byte small", "R_R88_8", "7f"),
    ("\t.byte neg", "R_R88_8", "ff"),
    ("\t.2byte t+1", "R_R88_16", "3512"),
    ("\tlda t", "R_R88_16", "153412"),
    ("\tjsr t", "R_R88_CALL16", "4d3412"),
    ("\tjmpz t+2", "R_R88_CALL16", "553612"),
    ("\tlda #lo(t+2)", "R_R88_LO8", "1436"),
    ("\tlda #hi(t)", "R_R88_HI8", "1412"),
    ("\t.byte lo(far)", "R_R88_LO8", "00"),
    ("\t.byte hi(far)", "R_R88_HI8", "40"),
    ("\tjpnz there", "R_R88_PCREL8", None),             # worked out below
    ("\t.4byte far", "R_R88_32", "00400100"),
    ("\t.2byte page(far)", "R_R88_PAGE16", "0a00"),
    ("\tlda #lo(page(far))", "R_R88_PAGE_LO8", "140a"),
    ("\tlda #hi(page(far))", "R_R88_PAGE_HI8", "1400"),
]
NUMBERS = {"R_R88_NONE": 0, "R_R88_8": 1, "R_R88_16": 2, "R_R88_CALL16": 3, "R_R88_LO8": 4,
           "R_R88_HI8": 5, "R_R88_PCREL8": 6, "R_R88_32": 7, "R_R88_PAGE16": 8,
           "R_R88_PAGE_LO8": 9, "R_R88_PAGE_HI8": 10}
SYMS = ["--defsym", "t=0x1234", "--defsym", "far=0x14000", "--defsym", "small=0x7F",
        "--defsym", "neg=-1", "--defsym", "__bank_page_base=0", "--defsym", "__bank_page_shift=13"]

# Out of range: the field, and the value
OVERFLOW = [
    ("\t.byte big8", "--defsym", "big8=0x100"),
    ("\t.byte low8", "--defsym", "low8=-129"),
    ("\t.2byte big16", "--defsym", "big16=0x10000"),
    ("\tjsr big16", "--defsym", "big16=0x10000"),
    ("\tjpnz away", "--defsym", "away=0x200"),
]


def assemble(t, work, name, text):
    s, o = os.path.join(work, name + ".s"), os.path.join(work, name + ".o")
    with open(s, "w") as f:
        f.write(text)
    rc, _, err = run([t["as"], "-o", o, s])
    check(rc == 0, "%s assembles: %s" % (name, err))
    return o


def set_flags(path, out, flags):
    d = bytearray(open(path, "rb").read())
    struct.pack_into("<I", d, 0x24, flags)
    open(out, "wb").write(d)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--tools", default=os.path.join(WORKSPACE, "r88-build", "binutils"))
    args = ap.parse_args()
    t = tools(args.tools)
    work = tempfile.mkdtemp(prefix="r88elf-")

    # One field per section, so each one's bytes can be found
    src = []
    for i, (line, _, _) in enumerate(FIELDS):
        src += ["\t.section .text.f%02d,\"ax\"" % i, line]
    src += ["\t.section .text.zb,\"ax\"", "\t.fill 0x40, 1, 0", "there:\tnop",
            "\t.section .text.entry,\"ax\"", "\t.globl _start", "_start:\tnop", ""]
    obj = assemble(t, work, "fields", "\n".join(src))
    if not os.path.exists(obj):
        return finish()

    # Header
    _, out, _ = run([t["readelf"], "-h", obj])
    for want in ("Class:\\s+ELF32", "little endian", "OS/ABI:\\s+UNIX - System V",
                 "Machine:\\s+Rocket88", "Flags:\\s+0x0$", "Type:\\s+REL"):
        check(re.search(want, out, re.M), "object header: %s" % want)
    d = open(obj, "rb").read()
    check(struct.unpack_from("<H", d, 18)[0] == 0x5288, "e_machine is EM_R88, $5288")

    # Relocations: number and type, one per field
    _, out, _ = run([t["readelf"], "-r", "-W", obj])
    sections = re.split(r"Relocation section '\.rela(\S+)'", out)
    got = {}
    for name, body in zip(sections[1::2], sections[2::2]):
        rows = [l.split() for l in body.splitlines() if re.match(r"\s*[0-9a-f]{8}\s", l)]
        got[name] = [(int(r[1], 16) & 0xFF, r[2]) for r in rows]
    for i, (line, rel, _) in enumerate(FIELDS):
        rows = got.get(".text.f%02d" % i, [])
        check(rows == [(NUMBERS[rel], rel)], "%r makes %s (%d) (got %r)" % (
            line.strip(), rel, NUMBERS[rel], rows))
    check("RELA" in run([t["readelf"], "-S", "-W", obj])[1], "relocation sections are SHT_RELA")

    # Values: linked at $0000, field i in its own section in order
    elf, mapf = os.path.join(work, "fields.elf"), os.path.join(work, "fields.map")
    rc, _, err = run([t["ld"], "-Ttext=0", "-Map", mapf, "-o", elf, obj] + SYMS)
    check(rc == 0, "ld links the fields: " + err)
    if rc == 0:
        binf = os.path.join(work, "fields.bin")
        run([t["objcopy"], "-O", "binary", "-j", ".text", elf, binf])
        image = open(binf, "rb").read()
        _, syms, _ = run([t["readelf"], "-s", "-W", elf])
        addr = {f[7]: int(f[1], 16) for f in (l.split() for l in syms.splitlines())
                if len(f) == 8 and f[0].endswith(":") and f[0] != "Num:"}
        # Where ld put each input section, from the map
        starts = {}
        for m in re.finditer(r"^ (\.text\.\S+)\s*\n?\s+0x([0-9a-f]+)\s+0x([0-9a-f]+)",
                             open(mapf).read(), re.M):
            starts[m.group(1)] = (int(m.group(2), 16), int(m.group(3), 16))
        for i, (line, rel, want) in enumerate(FIELDS):
            sec = ".text.f%02d" % i
            if sec not in starts:
                check(False, "%s is in the map" % sec)
                continue
            at, size = starts[sec]
            field = image[at:at + size].hex()
            if want is None:        # jpnz there: there - (P + 1), P its offset byte
                want = "54%02x" % ((addr["there"] - (at + 2)) & 0xFF)
            check(field == want, "%r: ld writes %s (got %s)" % (line.strip(), want, field))

    # Range checks
    for i, (line, opt, sym) in enumerate(OVERFLOW):
        o = assemble(t, work, "over%d" % i, "\t.text\n" + line + "\n")
        rc, _, err = run([t["ld"], "-Ttext=0x100", "-e", "0", "-o", os.path.join(work, "over.elf"),
                          o, opt, sym])
        check(rc != 0 and "truncated" in err, "%r with %s is out of range (got %r)" % (
            line.strip(), sym, err[-120:]))

    # e_flags: ISA extensions are ORed, and another ABI version or a
    # reserved bit is refused
    one = assemble(t, work, "one", "\t.text\n\t.globl _start\n_start:\tnop\n")
    two = assemble(t, work, "two", "\t.text\n\tnop\n")
    set_flags(one, one + ".x1", 0x01)
    set_flags(two, two + ".x2", 0x04)
    rc, _, err = run([t["ld"], "-o", os.path.join(work, "ext.elf"), one + ".x1", two + ".x2"])
    _, out, _ = run([t["readelf"], "-h", os.path.join(work, "ext.elf")])
    check(rc == 0 and re.search(r"Flags:\s+0x5, ABI v0, ISA extensions 0x5", out),
          "ld ORs the ISA extension bits (got %r)" % (err or re.findall(r"Flags:.*", out)))
    set_flags(two, two + ".abi1", 0x01000000)
    rc, _, err = run([t["ld"], "-o", os.path.join(work, "abi.elf"), one, two + ".abi1"])
    check(rc != 0 and "uses Rocket88 ABI version 1, and this linker knows 0" in err,
          "ld refuses an object of another ABI version (got %r)" % err)
    set_flags(two, two + ".res", 0x00000100)
    rc, _, err = run([t["ld"], "-o", os.path.join(work, "res.elf"), one, two + ".res"])
    check(rc != 0 and "with bits this linker doesn't know" in err,
          "ld refuses reserved e_flags bits (got %r)" % err)

    return finish()


def finish():
    print("%d passed, %d failed" % (passed, len(failures)))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
