# r88-backends

Compiler toolchain support for the [ROCKET88](https://github.com/SlithyMatt/rocket88) 8-bit CPU: a GNU binutils port, a GCC backend, a Clang/LLVM backend, and the shared pieces both depend on (ABI, ELF definitions, runtime library, C library port, linker scripts and an instruction-set simulator for testing).

Status: **binutils done** (milestone M2), with the object format and C ABI frozen as v0. See [docs/DESIGN.md](docs/DESIGN.md) for the design and integration plan, [docs/ELF.md](docs/ELF.md) for the object format and [docs/ABI.md](docs/ABI.md) for the C ABI.

| Path | |
|---|---|
| [docs/](docs) | The design, the ELF definition and the C ABI |
| [isa/](isa) | `opcodes.tsv`, the one description of the instruction set, made from the rocket88 docs; `gen_binutils.py` writes binutils' opcode table from it |
| [bsp/](bsp) | Board linker scripts (MiSTeRocket flat and banked, the Rocket88 Computer's boot RAM, generic ROM), and `r88-bank`, the bank packer |
| [sdk-glue/](sdk-glue) | The MiSTeRocket SDK converted for the GNU toolchain, with C headers |
| [tests/](tests) | Encoding tests (gas against r88asm), ELF conformance tests, link and bank packer tests (programs run on mremu), and ROM layout tests (run on the Verilog core) |
| [scripts/](scripts) | Building the toolchain |

## Building binutils
The port is on the `r88` branch of [SlithyMatt/binutils-gdb](https://github.com/SlithyMatt/binutils-gdb), based on binutils 2.47. Clone it beside this repository:
```
git clone -b r88 --filter=blob:none https://github.com/SlithyMatt/binutils-gdb.git ../binutils-gdb
scripts/build-binutils.sh           # installs r88-elf-as, r88-elf-ld, ... in ../r88-build/install/bin
python3 tests/encoding/test_encoding.py
python3 tests/elf/test_elf.py
python3 tests/link/test_link.py     # needs ../misterocket, for mremu
python3 tests/bank/test_bank.py
python3 tests/rom/test_rom.py       # needs ../rocket88 and Icarus Verilog
```

## Banked programs
A MiSTeRocket program too big for the flat 48 KB is linked with a script the bank packer writes. Give `r88-bank` the same files as ld, in the same order:
```
bsp/r88-bank -o prog.ld entry.o main.o ... libmisterocket.a
r88-elf-ld -T prog.ld -o prog.elf entry.o main.o ... libmisterocket.a
r88-elf-objcopy -O binary prog.elf prog.R88
```
If the program fits, `prog.ld` is the flat script. `--map FILE` lists where each section went and why; `-v` gives a summary.
Building needs a C compiler, make, bison and flex. Changing the fork's `configure.ac` or `Makefile.am` files also needs autoconf 2.69 and automake 1.15.1 exactly: `scripts/setup-autotools.sh` builds them.
