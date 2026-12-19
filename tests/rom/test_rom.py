#!/usr/bin/env python3
"""ROM layout tests: link one program with bsp/rom/rom.ld and with
bsp/r88computer/r88computer.ld, and run each on the ROCKET88 Verilog core
(rocket88's verilog/sim/tb_program.v, under Icarus Verilog), which starts
at the reset vector with a flat 64 KB memory and logs every write.

    python3 tests/rom/test_rom.py [--tools DIR] [--rocket88 DIR]

DIR is as for tests/encoding/test_encoding.py. The program's reset code
does what crt0 will: it sets SP from __stack, copies .data from its load
address and zeroes .bss. Then it uses each: a .data variable, a .bss
variable, a function pointer in .rodata, a pseudo-register and the stack.
"""

import argparse
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WORKSPACE = os.path.dirname(REPO)
BSP = os.path.join(REPO, "bsp")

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
            "objcopy": pick("r88-elf-objcopy", "binutils/objcopy"),
            "nm": pick("r88-elf-nm", "binutils/nm-new")}


PROGRAM = r"""
	.section .vectors,"a"
	.2byte on_irq, on_irq, _start	; IRQ, NMI, RESET

	.section .text.entry,"ax"
	.globl _start
	.type _start, @function
_start:
	lds __stack
	; .data: BC = from, DD = to, EE = how many
	ldb #hi(__data_start)
	ldc #lo(__data_start)
	exd
	ldb #hi(__data_load)
	ldc #lo(__data_load)
	exe
	ldb #hi(__data_size)
	ldc #lo(__data_size)
	exe				; EE = size, BC = from
.Lcopy:
	lda (bc)
	sta (dd)
	inc bc
	inc dd
	dec ee
	jpnz .Lcopy
	; .bss: BC = where, EE = how many
	ldb #hi(__bss_size)
	ldc #lo(__bss_size)
	exe
	ldb #hi(__bss_start)
	ldc #lo(__bss_start)
.Lzero:
	ldaz
	sta (bc)
	inc bc
	dec ee
	jpnz .Lzero
	jmp main

	.type on_irq, @function
on_irq:
	rti

	.section .data.vars,"aw"
counter: .2byte 0x1234
	.section .bss.vars,"aw",@nobits
total:	.skip 2
spare:	.skip 3

	.section .rodata.table,"a"
table:	.2byte add_five

	.section .text.main,"ax"
	.type main, @function
main:
	lda counter			; $34 from the copy
	add #1
	sta counter			; $35
	lda #7
	LDBC_TABLE
	jsr (bc)			; add_five: 12
	sta __r0
	pha				; at __stack - 1
	pla
	add counter			; 12 + $35 = $41
	sta total			; .bss
done:
	jmpr done

	.section TEXT_ADD_FIVE,"ax"
	.type add_five, @function
add_five:
	add #5
	rts
"""


def tb(rocket88, work):
    vvp = os.path.join(work, "tb_program.vvp")
    v = os.path.join(rocket88, "verilog")
    rc, _, err = run(["iverilog", "-g2005", "-o", vvp, "sim/tb_program.v", "Rocket88.v",
                      "r88_mc.v", "r88_regblock.v", "r88_alu.v", "r88_decoder.v"], cwd=v)
    check(rc == 0, "the Verilog testbench builds: " + err)
    return vvp if rc == 0 else None


def layout(t, vvp, rocket88, work, name, script, add_five_section):
    base = os.path.join(work, name)
    src = PROGRAM.replace("TEXT_ADD_FIVE", add_five_section).replace(
        "\tLDBC_TABLE\n", "\tldb #hi(table)\n\tldc #lo(table)\n")
    with open(base + ".s", "w") as f:
        f.write(src)
    rc, _, err = run([t["as"], "-o", base + ".o", base + ".s"])
    check(rc == 0, "%s: the program assembles: %s" % (name, err))
    rc, _, err = run([t["ld"], "-T", script, "-o", base + ".elf", base + ".o"])
    check(rc == 0, "%s: ld links it: %s" % (name, err))
    if rc:
        return None
    _, out, _ = run([t["nm"], base + ".elf"])
    syms = {f[2]: int(f[0], 16) for f in (l.split() for l in out.splitlines()) if len(f) == 3}
    rc, _, err = run([t["objcopy"], "-O", "verilog", "--verilog-data-width=1",
                      base + ".elf", base + ".hex"])
    check(rc == 0, "%s: objcopy writes a $readmemh image: %s" % (name, err))
    rc, _, err = run([t["objcopy"], "-O", "binary", base + ".elf", base + ".bin"])
    check(rc == 0, "%s: objcopy writes a binary image: %s" % (name, err))

    rc, out, err = run(["vvp", "-n", vvp, "+hex=" + base + ".hex",
                        "+stop=%04x" % syms["done"], "+max=200000"],
                       cwd=os.path.join(rocket88, "verilog"))
    lines = out.splitlines()
    check("END" in lines, "%s: the core runs it to done (%s)" % (
        name, lines[-1] if lines else err))
    mem = {}
    for l in lines:
        f = l.split()
        if f and f[0] == "W":
            mem[int(f[1], 16)] = int(f[2], 16)
    ds, bs = syms["__data_start"], syms["__bss_start"]
    check(mem.get(ds + 1) == 0x12, "%s: .data was copied from ROM to $%04X" % (name, ds))
    check(mem.get(ds) == 0x35, "%s: the .data variable counts" % name)
    check(all(mem.get(a) == 0 for a in range(bs + 2, bs + 5)),
          "%s: .bss was zeroed" % name)
    check(mem.get(bs) == 0x41, "%s: the result is right (got %r)" % (name, mem.get(bs)))
    check(mem.get(syms["__r0"]) == 12, "%s: the pseudo-register __r0 is at $%04X" % (
        name, syms["__r0"]))
    check(mem.get(syms["__stack"] - 1) == 12, "%s: the stack starts at __stack ($%04X)" % (
        name, syms["__stack"]))
    return syms, open(base + ".bin", "rb").read()


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--tools", default=os.path.join(WORKSPACE, "r88-build", "binutils"))
    ap.add_argument("--rocket88", default=os.path.join(WORKSPACE, "rocket88"))
    args = ap.parse_args()
    t = tools(args.tools)
    work = tempfile.mkdtemp(prefix="r88rom-")
    vvp = tb(args.rocket88, work)
    if vvp is None:
        return finish()

    r = layout(t, vvp, args.rocket88, work, "rom", os.path.join(BSP, "rom", "rom.ld"),
               ".text.add_five")
    if r:
        syms, image = r
        check(syms["_start"] == 0x8000 and len(image) == 0x8000 and image[-2:] == b"\x00\x80",
              "rom: the image is $8000-$FFFF, with the reset vector at $FFFE")

    r = layout(t, vvp, args.rocket88, work, "r88computer",
               os.path.join(BSP, "r88computer", "r88computer.ld"), ".text.boot_hi.add_five")
    if r:
        syms, image = r
        check(len(image) == 4096 and syms["_start"] == 0xF000,
              "r88computer: the image is the 4 KB boot RAM, starting with _start")
        check(0xFF20 <= syms["add_five"] < 0xFFFA, "r88computer: .text.boot_hi.* is above the I/O page")
        check(syms["__stack"] == 0x8000 and syms["__bss_start"] < 0x8000,
              "r88computer: variables and the stack are below the bank window")
    return finish()


def finish():
    print("%d passed, %d failed" % (passed, len(failures)))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
