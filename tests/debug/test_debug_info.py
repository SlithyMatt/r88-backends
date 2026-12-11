#!/usr/bin/env python3
"""Check DWARF line tables and call-frame info from both R88 compilers.

    python3 tests/debug/test_debug_info.py [--llvm DIR] [--install DIR]
        [--tools DIR]
"""

import argparse
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WORKSPACE = os.path.dirname(REPO)
SOURCE = os.path.join(HERE, "lines.c")
VARS = os.path.join(HERE, "vars.c")

passed = 0
failures = []


def check(condition, message):
    global passed
    if condition:
        passed += 1
    else:
        failures.append(message)
        print("FAIL:", message)


def run(command):
    result = subprocess.run(command, capture_output=True, text=True)
    return result.returncode, result.stdout + result.stderr


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--llvm", default=os.path.join(WORKSPACE, "r88-build", "llvm"))
    parser.add_argument("--install", default=os.path.join(WORKSPACE, "r88-build", "install"))
    parser.add_argument("--tools", default=os.path.join(WORKSPACE, "r88-build", "install", "bin"))
    args = parser.parse_args()

    compilers = {
        "GCC": [os.path.join(args.install, "bin", "r88-elf-gcc")],
        "Clang": [os.path.join(args.llvm, "bin", "clang"), "--target=r88"],
    }
    readelf = os.path.join(args.tools, "r88-elf-readelf")

    with tempfile.TemporaryDirectory(prefix="r88-dwarf-") as work:
        for name, compiler in compilers.items():
            obj = os.path.join(work, name.lower() + ".o")
            rc, output = run(
                compiler + ["-g", "-funwind-tables", "-O0", "-c", "-o", obj, SOURCE])
            check(rc == 0, "%s compiles debug fixture: %s" % (name, output.strip()))
            if rc:
                continue

            rc, info = run([readelf, "--debug-dump=info", obj])
            check(rc == 0 and re.search(r"Pointer Size:\s+4", info) is not None,
                  "%s uses four-byte DWARF addresses" % name)

            rc, line = run([readelf, "--debug-dump=rawline", obj])
            check(rc == 0 and re.search(r"Address size \(bytes\):\s+4", line) is not None,
                  "%s line table has four-byte addresses" % name)

            rc, decoded = run([readelf, "--debug-dump=decodedline", obj])
            has_source_line = re.search(
                r"^\s*lines\.c\s+3\s+(?:0x[0-9a-fA-F]+|[0-9]+)",
                decoded, re.MULTILINE)
            check(rc == 0 and has_source_line is not None,
                  "%s line table maps source line 3 to code" % name)

            rc, frames = run([readelf, "--debug-dump=frames-interp", obj])
            check(rc == 0 and re.search(r"\bra=7\b", frames) is not None
                  and "r5+2" in frames and "c-2" in frames,
                  "%s call-frame info matches the ABI's entry stack" % name)

            # Registers in locations are the ABI's (docs/ABI.md section 6):
            # 0-7 and 16-31
            obj2 = os.path.join(work, name.lower() + "-O2.o")
            rc, output = run(compiler + ["-g", "-O2", "-c", "-o", obj2, VARS])
            check(rc == 0, "%s compiles the variables fixture: %s" % (name, output.strip()))
            if rc == 0:
                rc, locs = run([readelf, "--debug-dump=info,loc", obj2])
                numbers = [int(n) for n in re.findall(
                    r"DW_OP_b?reg(?:x:)?\s*(\d+)", locs)]
                numbers += [int(n) for n in re.findall(
                    r"DW_OP_regval_type: (\d+)", locs)]
                bad = sorted(set(n for n in numbers if 8 <= n < 16 or n > 31))
                check(rc == 0 and numbers and not bad,
                      "%s names registers by their ABI numbers: %s" % (name, bad))
                # __rN is one 16-bit register, not two byte ones
                split = re.findall(r"DW_OP_reg(?:x:)?\s*(\d+) [^;\n]*; DW_OP_piece: 1; "
                                   r"DW_OP_reg(?:x:)?\s*(\d+)", locs)
                split = [p for p in split if int(p[0]) >= 16]
                check(not split, "%s describes __rN as one register: %s" % (name, split[:3]))
                # Pointers are 2 bytes, not the 4 of DWARF addresses
                pointers = re.findall(r"DW_TAG_pointer_type\)\n((?:    .*\n)*)", locs)
                check(pointers and all(re.search(r"DW_AT_byte_size\s*: 2\b", p)
                                       for p in pointers),
                      "%s gives pointer types their size" % name)

            if name in ("GCC", "Clang"):
                cfa_offsets = [int(offset) for offset in re.findall(r"\br5\+(\d+)\b", frames)]
                check(any(offset > 2 for offset in cfa_offsets)
                      and cfa_offsets[-1:] == [2],
                      "%s describes and restores its allocated stack frame" % name)

    print("%d passed, %d failed" % (passed, len(failures)))
    return bool(failures)


if __name__ == "__main__":
    sys.exit(main())
