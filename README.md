# r88-backends

Compiler toolchain support for the [ROCKET88](https://github.com/SlithyMatt/rocket88) 8-bit CPU: a GNU binutils port, a GCC backend, a Clang/LLVM backend, and the shared pieces both depend on (ABI, ELF definitions, runtime library, C library port, linker scripts and an instruction-set simulator for testing).

Status: **binutils in progress** (milestone M2). See [docs/DESIGN.md](docs/DESIGN.md) for the design and integration plan, and [docs/ELF.md](docs/ELF.md) for the object format.

| Path | |
|---|---|
| [docs/](docs) | The design, and the ELF definition |
| [isa/](isa) | `opcodes.tsv`, the one description of the instruction set, made from the rocket88 docs; `gen_binutils.py` writes binutils' opcode table from it |
| [bsp/](bsp) | Board linker scripts (MiSTeRocket, flat, for now) |
| [sdk-glue/](sdk-glue) | The MiSTeRocket SDK converted for the GNU toolchain, with C headers |
| [tests/](tests) | Encoding tests (gas against r88asm) and link tests (programs run on mremu) |
| [scripts/](scripts) | Building the toolchain |

## Building binutils
The port is on the `r88` branch of [SlithyMatt/binutils-gdb](https://github.com/SlithyMatt/binutils-gdb), based on binutils 2.47. Clone it beside this repository:
```
git clone -b r88 --filter=blob:none https://github.com/SlithyMatt/binutils-gdb.git ../binutils-gdb
scripts/build-binutils.sh           # installs r88-elf-as, r88-elf-ld, ... in ../r88-build/install/bin
python3 tests/encoding/test_encoding.py
python3 tests/link/test_link.py     # needs ../misterocket, for mremu
```
Building needs a C compiler, make, bison and flex. Changing the fork's `configure.ac` or `Makefile.am` files also needs autoconf 2.69 and automake 1.15.1 exactly: `scripts/setup-autotools.sh` builds them.
