#!/usr/bin/env python3
"""Bank packer tests: r88-bank places a generated program too big for the
flat layout, ld links it with the script r88-bank writes, and it runs on
mremu with --semihost. Also the placement rules, and a program that fits.

    python3 tests/bank/test_bank.py [--tools DIR] [--misterocket DIR]

DIR is as for tests/encoding/test_encoding.py.

The program is a binary tree of N functions, f0 calling f1 and f2, and so
on, each padded to PAD bytes, so that the tree needs several code banks.
Each adds its own constant to A and calls hot, a small routine that
counts calls, which r88-bank should keep in the main bank. Half the tree
is in an archive. The rest checks the placement rules:

  - fixed_fn is in .text.fixed.*: the main bank
  - pinned_fn is in .text.bank20.*: code bank 20
  - rel_a calls rel_b with jsrr: one bank
  - jt_target is a label (not a function) whose address is in a table:
    the main bank, as a stub can't stand in for it
  - leaf_nmi is called from an NMI handler throughout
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
PACKER = os.path.join(REPO, "bsp", "r88-bank")
FLAT = os.path.join(REPO, "bsp", "misterocket", "misterocket.ld")

N, PAD, ROUNDS = 63, 1500, 40
CONST = [(i * 37 + 11) & 0xFF for i in range(N)]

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
            "ar": pick("r88-elf-ar", "binutils/ar"), "objcopy": pick("r88-elf-objcopy", "binutils/objcopy")}


def tree_fn(i):
    out = ["\t.section .text.f%d,\"ax\"" % i, "\t.globl f%d" % i, "\t.type f%d, @function" % i,
           "f%d:" % i, "\tadd #%d" % CONST[i], "\tjsr hot"]
    for c in (2 * i + 1, 2 * i + 2):
        if c < N:
            out.append("\tjsr f%d" % c)
    out += ["\trts", "\t.fill %d, 1, 0" % (PAD - 4 - 3 - 3 * sum(c < N for c in (2 * i + 1, 2 * i + 2)) - 1),
            ""]
    return "\n".join(out)


MAIN = r"""
	.include "sdk_all.inc"
SEMI_PUTC = 0xFEF0
SEMI_EXIT = 0xFEF3

.macro CHECK value, code
	cpa #\value
	jmpz .Lok\@
	lda #\code
	jmp fail
.Lok\@:
.endm

	.section .bss.vars,"aw",@nobits
	.globl count
count:	.skip 2
nmis:	.skip 2
rounds:	.skip 1

	.section .rodata.ptrs,"a"
fptr:	.2byte f40		; a function in a bank: its stub
jtptr:	.2byte jt_target	; a label: it must stay in the main bank

	.section .text.main,"ax"
	.globl main
	.type main, @function
main:
	lda #0
	sta count
	sta count+1
	sta nmis
	sta nmis+1
	LDBC on_nmi
	LDDD 113
	lda #0
	jsr nmi_start
	lda #ROUNDS
	sta rounds
.Lround:
	lda #0
	jsr f0
	CHECK SUM, 1
	lda rounds
	sub #1
	sta rounds
	jmpz .Lrounds_done
	jmp .Lround
.Lrounds_done:
	jsr nmi_stop
	lda count
	CHECK lo(CALLS), 2
	lda count+1
	CHECK hi(CALLS), 3
	lda nmis+1		; hundreds of NMIs
	cpa #0
	jmpz .Lfew

	lda #1
	jsr fixed_fn
	CHECK 2, 4
	lda #1
	jsr pinned_fn
	CHECK 3, 5
	lda #1
	jsr rel_a
	CHECK 7, 6
	lda #0
	LDBC fptr
	jsr (bc)		; f40, through its stub
	CHECK F40, 7
	lda #1
	LDBC jtptr
	jsr (bc)
	CHECK 9, 8

	LDBC ok_msg
.Lprint:
	lda (bc)
	jmpz .Lexit
	sta SEMI_PUTC
	inc bc
	jmpr .Lprint
.Lexit:
	lda #0
	jmp fail
.Lfew:
	lda #9
fail:
	sta SEMI_EXIT
	jmpr fail

	.type on_nmi, @function
on_nmi:
	jsr leaf_nmi
	rts

	.section .rodata.msg,"a"
ok_msg:	.asciz "ok\n"

; Called from everywhere: r88-bank should keep it in the main bank
	.section .text.hot,"ax"
	.globl hot
	.type hot, @function
hot:
	pha
	lda count
	add #1
	sta count
	lda count+1
	adcz
	sta count+1
	pla
	rts

	.section .text.fixed.fixed_fn,"ax"
	.type fixed_fn, @function
fixed_fn:
	inc a
	rts
	.fill 3000, 1, 0

	.section .text.bank20.pinned_fn,"ax"
	.type pinned_fn, @function
pinned_fn:
	add #2
	rts

	.section .text.rel_a,"ax"
	.fill 3000, 1, 0
	.type rel_a, @function
rel_a:
	add #2
	jsrr rel_b		; relative: rel_b must be in the same bank, just after
	rts
	.section .text.rel_b,"ax"
	.type rel_b, @function
rel_b:
	add #4
	rts
	.fill 3000, 1, 0

	.section .text.jt,"ax"
jt_target:			; not a function
	add #8
	rts
	.fill 3000, 1, 0

	.section .text.leaf_nmi,"ax"
	.type leaf_nmi, @function
leaf_nmi:
	lda nmis
	add #1
	sta nmis
	lda nmis+1
	adcz
	sta nmis+1
	rts
	.fill 2000, 1, 0
"""


def subtree_sum(i):
    if i >= N:
        return 0
    return CONST[i] + subtree_sum(2 * i + 1) + subtree_sum(2 * i + 2)


def build(t, work):
    """The program's objects: main.o, tree_a.o (the first half of the tree),
    and libtree.a (the second half, one member per function)."""
    defs = "ROUNDS = %d\nSUM = %d\nCALLS = %d\nF40 = %d\n" % (
        ROUNDS, subtree_sum(0) & 0xFF, ROUNDS * N, subtree_sum(40) & 0xFF)
    srcs = {"main": defs + MAIN, "tree_a": "\n".join(tree_fn(i) for i in range(N // 2))}
    members = []
    for i in range(N // 2, N):
        srcs["t%d" % i] = tree_fn(i)
        members.append(os.path.join(work, "t%d.o" % i))
    for name, text in srcs.items():
        with open(os.path.join(work, name + ".s"), "w") as f:
            f.write(text)
        rc, _, err = run([t["as"], "-I", LIB, "-o", os.path.join(work, name + ".o"),
                          os.path.join(work, name + ".s")])
        if rc:
            check(False, "%s.s assembles: %s" % (name, err))
            return None
    rc, _, err = run([t["ar"], "rcs", os.path.join(work, "libtree.a")] + members)
    check(rc == 0, "ar builds libtree.a: " + err)
    return [os.path.join(work, "main.o"), os.path.join(work, "tree_a.o")]


def sdk(t, work):
    objs = []
    for src in sorted(glob.glob(os.path.join(LIB, "*.s"))):
        o = os.path.join(work, "sdk_" + os.path.basename(src)[:-2] + ".o")
        rc, _, err = run([t["as"], "-I", LIB, "-o", o, src])
        if rc:
            check(False, "%s assembles: %s" % (src, err))
        objs.append(o)
    lib = os.path.join(work, "libmisterocket.a")
    run([t["ar"], "rcs", lib] + [o for o in objs if not o.endswith("sdk_entry.o")])
    return os.path.join(work, "sdk_entry.o"), lib


def banks_of(script):
    """Section name -> page, from the script r88-bank wrote."""
    out, page = {}, None
    for line in script.splitlines():
        m = re.match(r"\s*\.bank(\d+) ", line)
        if m:
            page = int(m.group(1))
        m = re.match(r"\s*\S+\((\.text[^)]*)\)$", line)
        if m and page is not None:
            out[m.group(1)] = page
        if line.strip().startswith(".text 0x"):
            page = None
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--tools", default=os.path.join(WORKSPACE, "r88-build", "binutils"))
    ap.add_argument("--misterocket", default=os.path.join(WORKSPACE, "misterocket"))
    args = ap.parse_args()
    t = tools(args.tools)
    emu = os.path.join(args.misterocket, "emu", "mremu")
    work = tempfile.mkdtemp(prefix="r88bank-")
    entry, sdklib = sdk(t, work)
    objs = build(t, work)
    if objs is None:
        return finish()
    inputs = [entry] + objs + ["-L", work, "-ltree", sdklib]

    script, mapf = os.path.join(work, "prog.ld"), os.path.join(work, "prog.map")
    rc, _, err = run([sys.executable, PACKER, "-v", "-o", script, "--map", mapf] + inputs)
    check(rc == 0, "r88-bank places the program: " + err)
    if rc:
        return finish()
    text = open(script).read()
    where = banks_of(text)
    tree_pages = {where.get(".text.f%d" % i) for i in range(N)}
    check(len(tree_pages - {None}) >= 4,
          "the tree is spread over several code banks (got %r)" % sorted(map(str, tree_pages)))
    check(".text.hot" not in where, "hot, called from every function, stays in the main bank")
    check(".text.fixed.fixed_fn" not in where, ".text.fixed.* stays in the main bank")
    check(where.get(".text.bank20.pinned_fn") == 20, ".text.bank20.* goes to code bank 20")
    check(".text.rel_a" in where and where.get(".text.rel_a") == where.get(".text.rel_b"),
          "sections joined by a relative call share a bank")
    check(".text.jt" not in where, "code addressed as data stays in the main bank")
    check(".text._sdk_start" not in where, "the boot code stays in the main bank")
    check(re.search(r"libtree\.a:t\d+\.o\(\.text\.f\d+\)", text),
          "archive members are named archive:member(section)")
    far = re.search(r"far \(rw\)\s*: ORIGIN = 0x([0-9A-Fa-f]+)", text)
    last = max(p for p in where.values() if p is not None)
    check(far and int(far.group(1), 16) == (last + 1) * 0x2000,
          "far data starts at the page after the last code bank, %d (got %s)"
          % (last + 1, far.group(0) if far else "none"))

    elf, r88 = os.path.join(work, "prog.elf"), os.path.join(work, "prog.R88")
    rc, _, err = run([t["ld"], "-T", script, "-o", elf] + inputs)
    check(rc == 0, "ld links it with r88-bank's script: " + err)
    if rc:
        return finish()
    rc, _, err = run([t["objcopy"], "-O", "binary", elf, r88])
    check(rc == 0, "objcopy makes the .R88 file: " + err)
    size = os.path.getsize(r88)
    check(size > 0x10000, "the .R88 file is bigger than 64 KB (%d bytes)" % size)
    rc, out, _ = run([emu, "--headless", "--no-save", "--semihost", "--frames", "3000", r88])
    check(out == "ok\n", "it prints ok on mremu (got %r)" % out)
    check(rc == 0, "it exits with code 0 (got %d; see the CHECKs in this file)" % rc)

    # A program that fits gets the flat script
    small = os.path.join(work, "small.ld")
    with open(os.path.join(work, "tiny.s"), "w") as f:
        f.write("\t.section .text.main,\"ax\"\n\t.globl main\nmain:\trts\n")
    run([t["as"], "-o", os.path.join(work, "tiny.o"), os.path.join(work, "tiny.s")])
    rc, _, err = run([sys.executable, PACKER, "-o", small, entry, os.path.join(work, "tiny.o"), sdklib])
    check(rc == 0 and open(small).read() == open(FLAT).read(),
          "a program that fits gets the flat script: " + err)

    # A function bigger than a code bank goes in the main bank, where the
    # rest of the code can't, so that it's banked
    calls = "".join("\tjsr f%d\n" % i for i in range(6))
    funcs = "".join("\t.section .text.f%d,\"ax\"\nf%d:\trts\n\t.fill 0x1C00,1,0\n" % (i, i)
                    for i in range(6))
    with open(os.path.join(work, "huge.s"), "w") as f:
        f.write("\t.section .text.huge,\"ax\"\nhuge:\trts\n\t.fill 9000,1,0\n"
                "\t.section .text.main,\"ax\"\n\t.globl main\nmain:\tjsr huge\n" + calls +
                "\trts\n" + funcs)
    run([t["as"], "-o", os.path.join(work, "huge.o"), os.path.join(work, "huge.s")])
    hugemap = os.path.join(work, "huge.map")
    rc, _, err = run([sys.executable, PACKER, "--map", hugemap, "-o", small, entry,
                      os.path.join(work, "huge.o")])
    check(rc == 0 and re.search(r"\(\.text\.huge\)  \[bigger than a code bank\]",
                                open(hugemap).read()),
          "a function bigger than a code bank goes in the main bank: " + err)

    # And one bigger than the main bank too is refused
    with open(os.path.join(work, "huger.s"), "w") as f:
        f.write("\t.section .text.huge,\"ax\"\nhuge:\trts\n\t.fill 0xC000,1,0\n"
                "\t.section .text.main,\"ax\"\n\t.globl main\nmain:\tjsr huge\n\trts\n")
    run([t["as"], "-o", os.path.join(work, "huger.o"), os.path.join(work, "huger.s")])
    rc, _, err = run([sys.executable, PACKER, "-o", small, entry, os.path.join(work, "huger.o")])
    check(rc != 0 and "the main code bank needs" in err,
          "r88-bank refuses code bigger than the main bank (got %r)" % err)
    return finish()


def finish():
    print("%d passed, %d failed" % (passed, len(failures)))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
