# r88-backends

Compiler toolchain support for the [ROCKET88](https://github.com/SlithyMatt/rocket88) 8-bit CPU: a GNU binutils port, a GCC backend, a Clang/LLVM backend, and the shared pieces both depend on (ABI, ELF definitions, runtime library, C library port, linker scripts and an instruction-set simulator for testing). The toolchains target ROCKET88 v1.0 beta 2 and later (MiSTeRocket v1.0 beta 2), whose overflow flag they use for signed comparisons.

Status: **binutils done** (milestone M2), with the object format and C ABI frozen as v0, **LLVM's MC layer done** (M3a): llvm-mc assembles as gas does, **Clang compiles C** (M3b): about 1,300 of GCC's torture tests run correctly on mremu at -O0 and at -O2, banked and `__far` programs included, and **GCC compiles C** (M4): the same tests and programs pass with `r88-elf-gcc`. **The runtime and the C library are done** (M5): both compilers link picolibc and libmisterocket, `printf` works and a C port of the MiSTeRocket hello demo draws the same screen as the assembly one (both compilers' builds of it and of a `printf` hello world run on a MiSTer); both have software floating point. **Interop and conformance** (M6), **optimization** (M7) and **debugging** (M8: DWARF line tables and call-frame information, and `r88-elf-gdb` with mremu's GDB stub) are done too, and 1.0 is these features plus bug fixes. See [docs/DESIGN.md](docs/DESIGN.md) for the design and integration plan, [docs/ELF.md](docs/ELF.md) for the object format and [docs/ABI.md](docs/ABI.md) for the C ABI.

| Path | |
|---|---|
| [docs/](docs) | The design, the ELF definition and the C ABI |
| [isa/](isa) | `opcodes.tsv`, the one description of the instruction set, made from the rocket88 docs; `gen_binutils.py` and `gen_llvm.py` write binutils' and LLVM's instruction tables from it |
| [runtime/](runtime) | The C runtime: `crt0.s`, and the helpers the compilers call, hand-written in assembly and shared by both: multiply and divide, `memcpy` and the string functions (which picolibc leaves to it), `__far` access, frame access, soft float for float and double, and for Clang, shifts and `clz` |
| [libc/](libc) | What the C library adds for the Rocket88: its standard streams |
| [examples/](examples) | `hello.c`, the MiSTeRocket hello demo in C |
| [bsp/](bsp) | Board linker scripts (MiSTeRocket flat and banked, the Rocket88 Computer's boot RAM, generic ROM), and `r88-bank`, the bank packer |
| [sdk-glue/](sdk-glue) | The MiSTeRocket SDK converted for the GNU toolchain, with C headers |
| [tests/](tests) | Encoding tests (gas against r88asm), LLVM MC tests (llvm-mc against gas), ELF conformance tests, link and bank packer tests (programs run on mremu), ROM layout tests (run on the Verilog core), code generation tests (C programs compiled by Clang or GCC, run on mremu), and C library tests |
| [scripts/](scripts) | Building the toolchain |

## Releases
Each release on the [Releases](https://github.com/SlithyMatt/r88-backends/releases) page has the toolchains built for Linux (x64), macOS (Apple silicon) and Windows (x64), ready to unpack and use:
- `r88-gcc-VERSION-HOST`: binutils, `r88-elf-gdb` and `r88-elf-gcc`, with picolibc, the runtime and the MiSTeRocket SDK;
- `r88-clang-VERSION-HOST`: binutils, `r88-elf-gdb` and Clang, with the same libraries;
- `misterocket-sdk-c-VERSION.zip`: the MiSTeRocket SDK for C, with its [API reference](sdk-glue/API.md) as a PDF.

Each toolchain unpacks into one directory that works from wherever it is put; its `README.txt` says how to use it. Linking needs Python 3, for the bank packer.

## CI
GitHub Actions builds from the commits of the other repositories that [scripts/forks.txt](scripts/forks.txt) pins: `scripts/get-forks.sh` clones them beside this repository, and `scripts/get-forks.sh --update` writes the checkouts' commits into it, to move the pins.
- **Every push** ([check.yml](.github/workflows/check.yml)): binutils, mremu and r88asm, then the SDK conversion check and the encoding, ELF, link, bank packer and ROM tests, and the SDK package.
- **A tag `v*`** ([release.yml](.github/workflows/release.yml)): both toolchains for the three hosts and the SDK package, each built from nothing by `scripts/ci-build.sh` and checked by `scripts/test-package.sh`, which unpacks it elsewhere, builds programs with it, runs one on mremu and debugs one there with the package's GDB. On Linux the codegen and C library tests run with each compiler too. Then the packages are published as the tag's release. Run by hand, the workflow does the same without publishing.

`scripts/ci-build.sh gcc|clang|sdk VERSION` does locally what a release job does, in `../r88-build`.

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
Building needs a C compiler, make, bison and flex. Changing the fork's `configure.ac` or `Makefile.am` files also needs autoconf 2.69 and automake 1.15.1 exactly: `scripts/setup-autotools.sh` builds them.

## Debugging with GDB
The same fork has GDB's Rocket88 target. `scripts/build-gdb.sh` builds `r88-elf-gdb` into `../r88-build/install/bin`; it needs GMP and MPFR (Homebrew's `gmp` and `mpfr`, or `libgmp-dev` and `libmpfr-dev`), which it links statically. Build a program with `-g`, start it in mremu with its GDB stub, which pauses the CPU until the debugger resumes it, and connect:
```
scripts/build-gdb.sh
../r88-build/install/bin/r88-elf-gcc -g -O0 -o prog.elf prog.c
../r88-build/install/bin/r88-elf-objcopy -O binary prog.elf prog.R88
../misterocket/emu/mremu --gdb 1234 prog.R88 &
../r88-build/install/bin/r88-elf-gdb prog.elf -ex "target remote 127.0.0.1:1234"
```
Breakpoints, stepping and backtraces work with both compilers' code, banked code included: the line tables and call-frame information give bank-unique addresses (docs/ELF.md).

## Building LLVM and Clang
The LLVM target and Clang's support for it are on the `r88` branch of [SlithyMatt/llvm-project](https://github.com/SlithyMatt/llvm-project), based on LLVM 23.1. Clone it beside this repository. Building needs CMake and Ninja, and binutils (above). So that a 16 GB machine doesn't run out of memory, the script runs 4 compile jobs and 1 link at a time; `R88_COMPILE_JOBS` changes the 4.
```
git clone -b r88 --filter=blob:none https://github.com/SlithyMatt/llvm-project.git ../llvm-project
scripts/build-llvm.sh               # builds clang, llc, llvm-mc, llvm-objdump, ... in ../r88-build/llvm/bin
scripts/build-runtime.sh            # installs crt0, the runtime and the linker scripts in ../r88-build/llvm/r88-elf
python3 tests/mc/test_mc.py         # needs ../misterocket and ../rocket88, as above
python3 tests/codegen/test_codegen.py   # needs ../misterocket, and ../gcc (below)
```
After a change to `isa/opcodes.tsv`, run `python3 isa/gen_llvm.py` to rewrite the target's instruction table.

To compile and run a program:
```
../r88-build/llvm/bin/clang --target=r88 -O2 -o prog.elf prog.c
../r88-build/install/bin/r88-elf-objcopy -O binary prog.elf prog.R88
../misterocket/emu/mremu prog.R88
```
`-mboard=` picks the board: `misterocket` (the default; it defines `__MISTEROCKET__`), `r88computer` (`__R88COMPUTER__`) or `rom` (`__R88ROM__`). Clang links with `r88-elf-ld`, after running `r88-bank` for a MiSTeRocket program, so a program too big for the flat layout is spread over code banks without anything more. `__attribute__((fixed))` keeps a function in the main bank, and `__attribute__((bank(P)))` puts it in code bank P. `__far` data lives beyond the first 64 KB and is reached through 32-bit pointers, as in `const __far char table[] = ...`.

The code generation tests run C programs from `tests/codegen/c`, a generated banked program, and the GCC torture tests that `tests/codegen/torture.txt` lists. They need the torture tests from a GCC checkout; a sparse one is enough:
```
git clone --depth 1 --filter=blob:none --sparse https://github.com/gcc-mirror/gcc.git ../gcc
git -C ../gcc sparse-checkout set gcc/testsuite/gcc.c-torture
```
`--survey` runs all of them and counts what fails and why, `--survey --update` rewrites `torture.txt`, and naming tests (`test_codegen.py pr31448-2.c`) runs only those. A checkout of the GCC fork (below) has the torture tests too. `--compiler gcc` runs the same tests with `r88-elf-gcc`.

## Building GCC
The GCC backend is on the `r88` branch of [SlithyMatt/gcc](https://github.com/SlithyMatt/gcc), based on GCC 16.2. Clone it beside this repository. Building needs binutils (above), and GMP, MPFR and MPC (`brew install gmp mpfr libmpc`, or your system's packages; the script finds Homebrew's).
```
git clone -b r88 --filter=blob:none https://github.com/SlithyMatt/gcc.git ../gcc
scripts/build-gcc.sh                # installs r88-elf-gcc and libgcc in ../r88-build/install, and the runtime
python3 tests/codegen/test_codegen.py --compiler gcc
```
`r88-elf-gcc` compiles C only. It takes the same `-mboard=`, defines the same board macros, and has the same `fixed` and `bank(P)` attributes and `__far` as Clang. It links through `bsp/r88-ld` (installed as `r88-elf/bin/r88-ld`), which runs `r88-bank` and then `r88-elf-ld`, so banked programs need nothing more:
```
../r88-build/install/bin/r88-elf-gcc -O2 -o prog.elf prog.c
```
The two compilers share the ABI and the runtime; checking that their objects mix freely is M6's ABI matrix.
`python3 tests/debug/test_debug_info.py` checks four-byte DWARF addresses, line mappings, call-frame information and register numbers from both compilers. `python3 tests/debug/test_unwind.py` (which needs `../misterocket`'s mremu) runs a program of frames of every shape an instruction at a time, and checks that the call-frame information unwinds every frame right at each one, prologues and epilogues included. `python3 tests/link/test_link.py` also checks that banked line-table addresses use unique load addresses while other DWARF references retain their VMAs.

## The C library
The C library is [picolibc](https://github.com/picolibc/picolibc), with a Rocket88 port on the `r88` branch of [SlithyMatt/picolibc](https://github.com/SlithyMatt/picolibc). Clone it beside this repository, and build it for each compiler after the compiler (it needs [Meson](https://mesonbuild.com) and Ninja):
```
git clone -b r88 https://github.com/SlithyMatt/picolibc.git ../picolibc
scripts/build-libc.sh clang         # into ../r88-build/llvm/r88-elf
scripts/build-libc.sh gcc           # into ../r88-build/install/r88-elf
python3 tests/libc/test_libc.py     # printf, stdio, malloc, setjmp, ..., and the demo
```
Both drivers link it, and for the MiSTeRocket board libmisterocket, the SDK, whose headers are `<misterocket/sdk.h>` and the rest. `stdout` goes to the screen's text layer and to mremu's `--semihost` output. `printf` and `scanf` handle integers only, unless the program is compiled and linked with `-DPICOLIBC_FLOAT_PRINTF_SCANF` (float; pass values through `printf_float()`) or `-DPICOLIBC_DOUBLE_PRINTF_SCANF`: the floating-point versions are 25-50 KB. [examples/hello.c](examples/hello.c) is the MiSTeRocket hello demo in C:
```
../r88-build/install/bin/r88-elf-gcc -O2 -o hello.elf examples/hello.c
../r88-build/install/bin/r88-elf-objcopy -O binary hello.elf hello.R88
../misterocket/emu/mremu hello.R88
```

## Starfall benchmark game
[examples/starfall.c](examples/starfall.c) is a small side-scrolling shooter built with the MiSTeRocket SDK. Move with the arrows or WASD, fire with Space or controller A/B, and start or restart with Enter or controller Start. Compile it with either compiler; use the same optimization and metrics options when comparing:
```
../r88-build/install/bin/r88-elf-gcc -O2 -DGAME_METRICS=1 -o starfall-gcc.elf examples/starfall.c
../r88-build/llvm/bin/clang --target=r88 -O2 -DGAME_METRICS=1 -o starfall-clang.elf examples/starfall.c
../r88-build/install/bin/r88-elf-objcopy -O binary starfall-gcc.elf starfall-gcc.R88
../r88-build/install/bin/r88-elf-objcopy -O binary starfall-clang.elf starfall-clang.R88
../misterocket/emu/mremu --semihost --fixed-random 1 starfall-gcc.R88
../misterocket/emu/mremu --semihost --fixed-random 1 starfall-clang.R88
```
`GAME_METRICS=1` enables the optional CPU-cycles-per-update display; press M to toggle it. The cycle counter is available in mremu with `--semihost` and reads as unavailable on hardware. For a meaningful comparison, use the same emulator, seed, compiler options and gameplay/input sequence for each build.

For repeatable game-workload measurements, compile the deterministic benchmark mode:
```
../r88-build/install/bin/r88-elf-gcc -O2 -DSTARFALL_BENCHMARK=1 -o starfall-bench-gcc.elf examples/starfall.c
../r88-build/llvm/bin/clang --target=r88 -O2 -DSTARFALL_BENCHMARK=1 -o starfall-bench-clang.elf examples/starfall.c
../r88-build/install/bin/r88-elf-objcopy -O binary starfall-bench-gcc.elf starfall-bench-gcc.R88
../r88-build/install/bin/r88-elf-objcopy -O binary starfall-bench-clang.elf starfall-bench-clang.R88
../misterocket/emu/mremu --headless --no-save --semihost --fixed-random 1 starfall-bench-gcc.R88
../misterocket/emu/mremu --headless --no-save --semihost --fixed-random 1 starfall-bench-clang.R88
```
The benchmark runs 512 scripted updates by default, including game logic, sprite drawing and the HUD, and reports total cycles, cycles per update and a state checksum. Initialization, input polling and frame waiting are outside the timed loop. Set `STARFALL_BENCHMARK_FRAMES` to use another update count.

## Compiler benchmarks
[examples/coremark_style.c](examples/coremark_style.c) and [examples/dhrystone.c](examples/dhrystone.c) provide compact integer benchmarks for comparing the compilers. Both report a checksum and CPU cycles per iteration; the counter requires mremu's `--semihost` option. These are CoreMark-style and Dhrystone-style workloads, not the official benchmark sources or certified scores.
```
../r88-build/install/bin/r88-elf-gcc -O2 -o coremark-gcc.elf examples/coremark_style.c
../r88-build/llvm/bin/clang --target=r88 -O2 -o coremark-clang.elf examples/coremark_style.c
../r88-build/install/bin/r88-elf-gcc -O2 -o dhrystone-gcc.elf examples/dhrystone.c
../r88-build/llvm/bin/clang --target=r88 -O2 -o dhrystone-clang.elf examples/dhrystone.c
```
Each benchmark links picolibc for its report. Convert each ELF with `r88-elf-objcopy -O binary` and run the resulting `.R88` file in `mremu --headless --semihost --no-save`. `COREMARK_ITERATIONS` (default 10) and `DHRYSTONE_ITERATIONS` (default 1000) can be overridden with `-D`; compare builds using identical iteration counts and compiler options.

## Floating-point helper benchmark
[examples/fp_bench.c](examples/fp_bench.c) measures 128 single-precision and 32 double-precision adds, multiplies and divides. It reports cycles and a result checksum for each helper; use identical options and mremu settings for comparisons:
```
../r88-build/install/bin/r88-elf-gcc -O2 -o fp-gcc.elf examples/fp_bench.c
../r88-build/llvm/bin/clang --target=r88 -O2 -o fp-clang.elf examples/fp_bench.c
../r88-build/install/bin/r88-elf-objcopy -O binary fp-gcc.elf fp-gcc.R88
../r88-build/install/bin/r88-elf-objcopy -O binary fp-clang.elf fp-clang.R88
../misterocket/emu/mremu --headless --no-save --semihost --fixed-random 1 fp-gcc.R88
../misterocket/emu/mremu --headless --no-save --semihost --fixed-random 1 fp-clang.R88
```

`examples/far_access.c` compares ordinary `__far` indexing with the sequential
byte iterator in `<misterocket/far_iter.h>`. The iterator maps slot 6 once,
walks the mapped window, changes pages only at 8 KB boundaries, and restores
the prior mapping at `r88_far_iter_end`; always pair each begin with an end,
and do not let other code remap slot 6 while the iterator is active.
```
../r88-build/install/bin/r88-elf-gcc -O2 -mstatic-frames -o far-access-gcc.elf examples/far_access.c
../r88-build/llvm/bin/clang --target=r88 -O2 -mllvm -r88-static-frames -o far-access-clang.elf examples/far_access.c
../r88-build/install/bin/r88-elf-objcopy -O binary far-access-gcc.elf far-access-gcc.R88
../r88-build/install/bin/r88-elf-objcopy -O binary far-access-clang.elf far-access-clang.R88
../misterocket/emu/mremu --headless --no-save --semihost --fixed-random 1 far-access-gcc.R88
../misterocket/emu/mremu --headless --no-save --semihost --fixed-random 1 far-access-clang.R88
```

## Building on Windows
binutils, GCC, LLVM and picolibc build on Windows in an [MSYS2](https://www.msys2.org) UCRT64 shell (`winget install MSYS2.MSYS2`), which has the tools they need:
```
pacman -S --needed make bison flex diffutils git perl mingw-w64-ucrt-x86_64-{gcc,gmp,mpfr,mpc,isl,cmake,meson,ninja,python}
```
Clone the forks with `-c core.autocrlf=false` (as in `git clone -c core.autocrlf=false -b r88 ...`): GCC's build fails on files checked out with CRLF line ends, which Git for Windows gives by default. Then run the scripts above as they are, from the UCRT64 shell. The tools are native Windows programs, so the scripts give them Windows paths (`C:/...`), and as a native `r88-elf-gcc` can't run `bsp/r88-ld`, a Python script, `build-runtime.sh` installs `r88-ld.exe` in its place, which runs it with `python.exe` from `PATH` (or `%R88_PYTHON%`). Clang's driver runs `r88-bank` with the same Python. binutils and GCC then run from any shell; Clang needs the UCRT64 DLLs, so outside that shell add `C:\msys64\ucrt64\bin` to `PATH`. `tests/libc/test_libc.py` passes with both compilers, but `tests/codegen/test_codegen.py` doesn't run on Windows yet.

mremu builds in the same shell with SDL2 (`pacman -S mingw-w64-ucrt-x86_64-SDL2`, then `make` in `../misterocket/emu`). The tests need a build with `--semihost`.

## Banked programs
A MiSTeRocket program too big for the flat 48 KB is linked with a script the bank packer writes. Give `r88-bank` the same files as ld, in the same order:
```
bsp/r88-bank -o prog.ld entry.o main.o ... libmisterocket.a
r88-elf-ld -T prog.ld -o prog.elf entry.o main.o ... libmisterocket.a
r88-elf-objcopy -O binary prog.elf prog.R88
```
If the program fits, `prog.ld` is the flat script. `--map FILE` lists where each section went and why; `-v` gives a summary. Clang does all of this itself when it links a MiSTeRocket program.
