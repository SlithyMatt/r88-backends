# Rocket88 Compiler Backends: Preliminary Design and Integration Plan

Status: **draft for discussion**. Anything marked *Proposed* can change until the ABI is frozen at milestone M2. Settled decisions are listed under [Decisions](#decisions).

This repository is the home for C/C++ toolchain support for the [ROCKET88](https://github.com/SlithyMatt/rocket88) 8-bit CPU. The goal is a GCC port and a Clang/LLVM port that share an object file format, a calling convention, a runtime library and a test setup, so code built with either compiler links with the other. Code built with either compiler also links with the hand-written assembly of the [MiSTeRocket](https://github.com/SlithyMatt/misterocket) SDK.

## Decisions
| Date | Decision |
|---|---|
| 2026-12-06 | Plain `char` is **unsigned**. |
| 2026-12-06 | `double` is **64-bit** IEEE. `float` is 32-bit and is the type **recommended for most programs** (section 6.1). |
| 2026-12-06 | **MiSTeRocket is the primary platform.** It has no boot ROM. A program is a bare-metal image that runs from `$0000` (MiSTeRocket) or from the reset vector (other systems). |
| 2026-12-06 | There is **one ISA** for now. Later versions may add instructions at opcodes that are currently NOPs, so the toolchain reserves a way to enable them (section 6.6). |
| 2026-12-06 | **Banked memory is supported from the start**, for MiSTeRocket (section 7). |
| 2026-12-06 | The compiler ABI **adopts the MiSTeRocket SDK calling convention** (section 6.3), so C and the SDK can call each other directly. |
| 2026-12-06 | The **SDK is converted to GNU assembler syntax** by a script, as libmisterocket (section 11.4). r88asm stays as it is. |
| 2026-12-06 | SDK routines that report in the **carry flag get C wrappers** that return a `bool` (section 6.3). |
| 2026-12-06 | Test builds use the unused **"Reserved / debug" I/O range `$FEF0-$FEFF`** for semihosting (section 12.1). |
| 2026-12-06 | The SDK's `rand` is renamed **`sdk_rand`** (in the misterocket repo), so it doesn't clash with the C library's `rand`. |
| 2026-12-06 | **Code can be placed anywhere**: in any bank, in slot 6, and in banks on the Rocket88 Computer from v1. The packer aims the **main code bank** at the boot code and the most commonly called routines (sections 7.1, 7.2, 7.4). |
| 2026-12-06 | mremu implements the semihosting registers too, with `--semihost` (section 12.1). |
| 2026-12-06 | **No separate simulator (r88run, milestone M1, is dropped).** mremu with `--headless --semihost` runs test programs, banked ones included, with its real MMU, and runs a small one, start to exit, in about 5 ms. What r88run was to add goes into mremu instead: call-count profiles for the bank packer (M7) and a GDB stub (M8) (section 12.1). |
| 2026-12-06 | The forks track the **newest stable release series**: binutils 2.47, GCC 16 and LLVM 23 today (section 13). Upstreaming is a stretch goal. For now, users clone the forks. |
| 2026-12-06 | **ELF v0 numbers** are in [ELF.md](ELF.md): `EM_R88` = `0x5288` (unregistered, in the range unofficial ports use) and relocations 0–10. `R_R88_PCREL8` is S + A − P, with the −1 for "relative to the next instruction" in the addend, as ELF targets usually do it. |
| 2026-12-06 | gas also reads r88asm's **`sym & $FF` and `sym >> 8`** as `lo(sym)` and `hi(sym)` when `sym` is relocatable, and `'A'` character constants, so hand-written r88asm code needs fewer changes (section 5). |
| 2026-12-06 | Bank windows follow the MiSTeRocket docs (section 7.1). **Banking is automatic from the start**: small programs just use the default banks (the reset mapping), and larger ones are packed into banks at link time (section 7.2). |
| 2026-12-06 | **ELF and the ABI are frozen as v0** ([ELF.md](ELF.md), [ABI.md](ABI.md)). Later additions must not change how existing objects work together; anything that would makes ABI v1, recorded in `e_flags` bits 24–31, and ld refuses to mix versions. Settled with the freeze: `wchar_t` is 16-bit `int` (Unicode needn't be supported), `enum` is `int`-sized, bit-fields pack from bit 0 across bytes, a large-struct return gives its address back in BC, variadic arguments are promoted, and the DWARF register numbers. |
| 2026-12-07 | **`__far` is lowered in LLVM IR.** A pass (`R88LowerFar`) turns far pointers into 32-bit linear addresses and far loads and stores into `__far_read*`/`__far_write*` calls, before instruction selection. Far data goes in `.far.rodata` and `.far.data`, which the MiSTeRocket script places from `0x10000` (section 7.3). |
| 2026-12-07 | **Clang's driver** takes `-mboard=` (`misterocket`, the default, `r88computer` or `rom`) and defines `__MISTEROCKET__`, `__R88COMPUTER__` or `__R88ROM__`. Its sysroot, `r88-elf` beside clang's `bin`, holds `lib/crt0.o`, `lib/libr88rt.a` and `lib/bsp/` (the board scripts and `r88-bank`). Linking a MiSTeRocket program runs `r88-bank` and then `r88-elf-ld` with the script it wrote (section 9). |
| 2026-12-07 | Clang compiles with **function and data sections on**, and without unwind tables or `.addrsig`, which GNU ld doesn't need. |
| 2026-12-07 | **GCC keeps values only in the pseudo-registers.** A, BC, DD and EE are fixed registers that carry arguments and results, and each instruction pattern's output routine works through A and BC, as LLVM's does. Compare and branch are one pattern, with no CC register (section 10). |
| 2026-12-07 | **`r88-elf-gcc` links through `bsp/r88-ld`**, a wrapper that runs `r88-bank` and then `r88-elf-ld` with the script it wrote, as Clang's driver does itself. It is installed as `r88-elf/bin/r88-ld` in GCC's tool directory, which also holds `crt0.o`, `libr88rt.a` and `lib/bsp`. |
| 2026-12-07 | **libgcc takes multiply and divide from libr88rt** (shared with Clang) and uses **fp-bit** for float and double, as MSP430 does: soft-fp assumes a 32-bit `unsigned` (section 10). (Soft float has since been hand-written for both compilers: the rows below.) |
| 2026-12-07 | **Far data has its own memory region.** In the flat MiSTeRocket layout it starts at `0x10000`; in the banked one, `r88-bank` starts it at the first page after the last code bank, since banks start at page 8 too. |
| 2026-12-07 | **crt0 copies `.data` on every start.** On MiSTeRocket `.data`'s initial values are loaded at `0x10000` and up, out of the CPU's sight, and crt0 copies them by DMA, so the OSD Reset gets them too; the ROM scripts load them after the constants and crt0 copies them with the CPU. crt0 then calls `__r88_board_init` (the scripts default it to nothing; libmisterocket's sets the vectors, seeds `sdk_rand` and turns on the frame interrupt), runs `.preinit_array` and `.init_array`, and calls `main` and `exit` (section 11.3). |
| 2026-12-07 | **picolibc is the C library**, on the `r88` branch of a fork, built for each compiler by `scripts/build-libc.sh`. libm is in `libc.a`. `stdout` and `stderr` write through `__r88_putc`: libr88rt's writes the semihosting port; libmisterocket's also draws on the text layer, which it turns on the first time. **`printf` is the integer one by default**, since the floating-point ones are 25-50 KB; `-DPICOLIBC_FLOAT_PRINTF_SCANF` (or `_DOUBLE_`) picks another at link time, as picolibc's specs do, in both drivers. |
| 2026-12-07 | Both drivers link **`--start-group -lc -lmisterocket -lr88rt --end-group`** (with `-lgcc` for GCC; `-lmisterocket` for the misterocket board only), so a board library's `__r88_putc` and `__r88_board_init` win over the defaults. `r88-bank` follows groups and `--defsym`, and skips ld's other options. |
| 2026-12-07 | **Clang's soft float is compiler-rt's C routines**, compiled with Clang into libr88rt; GCC keeps libgcc's fp-bit. Both use libgcc's names and a 16-bit `int` comparison result. Both are correct bit for bit, and both are large (section 11.1): hand-written assembly is still the plan. (Soft float has since been hand-written for both compilers: the rows below.) |
| 2026-12-07 | **Clang reaches stack slots through small runtime calls** (`__r88_ldf`, `__r88_stf` and the 8-bit ones, `runtime/frame.s`) when a call is shorter than forming the address inline: 11 bytes against about 17 for a 16-bit slot. Frames stay dynamic, so code stays reentrant and interrupt handlers may call anything; the helpers use only registers and the stack and are pinned to the main bank. `-mllvm -r88-inline-frame-access` turns them off. |
| 2026-12-07 | **Soft float is hand-written and shared by both compilers**, a routine at a time, starting with float: add and subtract (`runtime/fadd.s`, 720 bytes against compiler-rt's 6.7 KB), multiply (`fmul.s`, 510 bytes against 4.6 KB, and about 20 times as fast), divide (`fdiv.s`, 500 bytes against 5.7 KB), the comparisons (`fcmp.s`, 250 bytes, one routine under all of libgcc's names), and negation and the conversions to and from 32- and 64-bit integers and double (`fconv.s`; out of range, a conversion to an integer gives the type's limit, as compiler-rt's). That is all of float but `__powisf2`, a short loop over multiply and divide, which stays C (compiler-rt's for Clang, libgcc2's for GCC). The exponent's range (overflow, and underflow into subnormals), rounding and packing, and the special results, are shared (`fpack.s`, in the main bank, since the routines jump there). They round to nearest even with subnormals, as compiler-rt and fp-bit do, and return the default NaN. libgcc leaves out each fp-bit routine that libr88rt has (`LIB2FUNCS_EXCLUDE`), and `scripts/build-runtime.sh` drops it from Clang's compiler-rt list. `tests/codegen/c/fadd.c`, `fmul.c`, `fdiv.c` and `fconv.c` check them bit for bit. |
| 2026-12-07 | **Double is hand-written and shared too**, which lifts Clang's known limitation: compiler-rt's `__adddf3`, `__muldf3` and `__divdf3` were 9-12 KB each, more than an 8 KB code bank, so programs that used `double` didn't link with Clang. Now add and subtract (`runtime/dadd.s`, 1.2 KB), multiply (`dmul.s`, 860 bytes), divide (`ddiv.s`, 810 bytes), the comparisons (`dcmp.s`, 300 bytes) and negation and the conversions to and from 32- and 64-bit integers (`dconv.s`, 400-520 bytes each) are assembly, and against libgcc's fp-bit they are 9 (add), 48 (multiply), 13 (divide) and 3-7 times (the rest) as fast. `__powidf2` stays C. A double's 64-bit mantissa (the 53 bits, and 8 for rounding) doesn't fit in the caller-saved pseudo-registers with the operands, so each routine but the comparisons and the conversions to integers first pushes `__r8`-`__r15` (`__r88_save_hi`, `hisave.s`, 150 bytes in the main bank), and restores them before returning, from the shared end (`dpack.s`, 460 bytes in the main bank: the exponent's range, rounding, packing and the special results). libgcc builds no fp-bit at all now (`FPBIT`, `DPBIT` empty in `t-r88`), nor libgcc2's conversions between floating point and 64-bit integers. `tests/codegen/c/dadd.c`, `dmul.c`, `ddiv.c`, `dcmp.c` and `dconv.c` check them bit for bit, including near-ties that only the sticky bit decides, and `double.c` runs with Clang too. |
| 2026-12-07 | **Multiply, divide and modulo are hand-written** (`runtime/muldiv.s`, for 16, 32 and 64 bits, signed and unsigned, under libgcc's names), replacing `libcalls.c`, for both compilers. Multiplication is shift and add with the smaller operand as the multiplier, stopping when what is left of it is 0; division is shift and subtract after skipping the dividend's leading zero bytes, one routine for each width under its four names. The 64-bit ones save `__r8`-`__r15` for room, as double does (`hisave.s`). They are 4-6 times as fast as the C at 16 bits, 10-11 times at 32 and 14-18 times at 64 (a 32-bit division by 10, as `printf` does, from 39,000 cycles to 3,800). Division by 0 still gives all ones, and the dividend as the remainder. `tests/codegen/c/muldiv.c` (`tools/gen_muldiv.py`) checks every width and sign. |
| 2026-12-07 | **The string functions compilers call, and the most used others, are hand-written in libr88rt and picolibc leaves its own out**: `memcpy` (with `memmove`), `memset`, `strlen`, `memcmp`, `strcmp`, `strncmp`, `strcpy` and `strchr`, one file each in `runtime/` (so a program can still define any other), replace `string.c`. The pointers stay in BC and DD, which `LDA`/`STA (BC)`/`(DD)` and 16-bit `INC`/`DEC` walk, with a count in EE; `memcpy` and `memset` do four bytes a turn. They are 10-13 times as fast as plain C loops (`memcpy` of 200 bytes: 2,300 cycles against 28,500). picolibc's `libc/machine/r88/meson.build` names them, which makes `libc/string` leave its own out: both drivers link libc before libr88rt in one group, so libc's would otherwise win. `tests/codegen/c/string.c` checks them against plain loops. |
| 2026-12-07 | **`__far` access and Clang's `clz` are hand-written too**, the last of libr88rt's C: `runtime/far.s` maps the page once for a 16- or 32-bit value and steps to the next page only if the value straddles the window's end (2-6 times as fast as `far.c`; still putting slot 6's page back, which `tests/codegen/c/far.c` now checks), and `runtime/clang/clz.s` finds the first nonzero byte from the top (`tests/codegen/c/clz.c`). |
| 2026-12-07 | **Clang's 32- and 64-bit shifts** by a variable count, or by a constant that isn't whole bytes, call `__ashlsi3` and the like, which are **hand-written** (`runtime/clang/shift.s`); by whole bytes they are inline. |
| 2026-12-08 | **CI and releases.** The forks and the MiSTeRocket and ROCKET88 repositories are pinned by commit in `scripts/forks.txt` rather than as submodules (`scripts/get-forks.sh` clones them shallow beside this repository, as the build scripts expect). Every push builds binutils and runs everything but the compilers' tests; a tag `v*` builds the GCC and Clang toolchains for Linux x64, macOS arm64 and Windows x64 and the SDK package, tests them and publishes them as a GitHub Release. Each toolchain is one relocatable directory: GCC is configured without absolute paths to its tools (`R88_RELOCATABLE`) and with GMP, MPFR and MPC built in (MSYS2's DLLs, copied beside the programs, on Windows). The SDK for C has a hand-written API reference, `sdk-glue/API.md`, printed to PDF for the release. |
| 2026-12-09 | **The ISA baseline is ROCKET88 v1.0 beta 2**, which adds the overflow flag V (bit 1 of P: set by ADD, ADC, SUB, SBC, the compares, 8-bit INC/DEC and NEG), `LDA P` (`$A0`) and the relative branches `JPVS` and `JPVC` (`$A4`, `$AC`). They are part of the base ISA, not an extension: there is no option for older cores, and objects aren't marked in `e_flags`; beta 1 cores aren't supported. Both compilers compare signed values with a plain subtraction and turn S xor V into S (`jpvc` over `xor #$80`), where they used to flip both operands' sign bits; GCC tests the sign alone against 0 and -1. `p` is a register name, so the compilers quote a symbol named `p`, as they do `a` and `bc`. |
| 2026-12-10 | **Release 1.0 is the toolchains' current features plus bug fixes.** Nothing in M9 (LLD, banked data, Rust, an ISA extension) is in 1.0; it comes after. `v1.0-beta.2` is the first beta with this scope. |
| 2026-12-10 | **GDB ships in both toolchain packages.** `scripts/build-gdb.sh` builds `r88-elf-gdb` with GMP and MPFR linked statically and without Python, expat or the other optional libraries, so a package needs nothing more on any host; `scripts/test-package.sh` debugs a program on mremu with it. |
| 2026-12-06 | **Rocket88 Computer programs run from its boot RAM** (`$F000-$FFFF`, loaded with the FPGA), its only way to run a program today. SDRAM programs, and banked code there (section 7.4), wait until something can load them (section 2.2). |

## Contents
1. [Target summary: what the ISA gives a compiler](#1-target-summary-what-the-isa-gives-a-compiler)
2. [Target platforms](#2-target-platforms)
3. [Toolchain architecture](#3-toolchain-architecture)
4. [Object format: ELF for Rocket88](#4-object-format-elf-for-rocket88)
5. [Assembly syntax](#5-assembly-syntax)
6. [C data model and ABI](#6-c-data-model-and-abi)
7. [Banked memory](#7-banked-memory)
8. [Code generation strategy](#8-code-generation-strategy)
9. [LLVM/Clang backend](#9-llvmclang-backend)
10. [GCC backend](#10-gcc-backend)
11. [Runtime, C library and startup](#11-runtime-c-library-and-startup)
12. [Emulator and testing](#12-emulator-and-testing)
13. [Repository layout and upstream strategy](#13-repository-layout-and-upstream-strategy)
14. [Integration plan and milestones](#14-integration-plan-and-milestones)
15. [Risks and open questions](#15-risks-and-open-questions)

---

## 1. Target summary: what the ISA gives a compiler

The facts below come from the `rocket88` README and `doc/*.md`. They drive most of the decisions in this document.

**Registers**
| Register | Width | Use for a compiler |
|---|---|---|
| A | 8 | Accumulator. The only destination of ADD/SUB/AND/OR/XOR/NEG, and the only register that LDA/STA `(DD)` can use. |
| B, C | 8 | General purpose. They make up BC. INC/DEC/INV/shifts work on them directly, and they can be compared (CPB/CPC). |
| BC | 16 | The only general pointer register. Indirect `(BC)` costs the same as a register operand (2 cycles). |
| DD, EE | 16 | Shadow pairs. Only EXD/EXE (swap with BC), INC/DEC, and for DD, `LDA (DD)`/`STA (DD)`. |
| SP | 16 | Full 64 KB hardware stack, growing down. The only way to read it is `LBCS` (BC := SP), and `LDS` writes it. |
| P | 8 | Flags S, Z, C, I, D, K, V (bit 1, from v1.0 beta 2). `LDA P` copies P to A. |

**Addressing**: zero (the operand is the constant 0, encoded in the opcode), register, immediate, absolute (16-bit), `(BC)` indirect, `(DD)` for A only, and push/pull. There is **no indexed addressing and no SP-relative addressing**. There is **no zero page**: an absolute access costs 4 cycles wherever it is.

**Arithmetic**: only 8-bit ADD/ADC/SUB/SBC and logic ops into A. Shifts and rotates move 1 bit at a time. There is no multiply or divide. The only 16-bit operations are INC/DEC of BC/DD/EE (which set Z only) and the swaps.

**Flags quirks the backend must model exactly**
- SUB/SBC set C on a **borrow**. CPA/CPB/CPC set C on **no borrow** (A ≥ operand). These are opposite senses.
- Signed `<` is S xor V after a subtraction or compare (S alone is only bit 7 of the difference). Only relative branches test V (`JPVS`, `JPVC`), so the compilers flip S where V is set and branch on S.
- Loads (LDA/LDB/LDC, PLx) set S and Z. Stores and pushes don't touch flags. EXD/EXE set Z from the new BC.
- When D is set, ADD/ADC/SUB/SBC do BCD arithmetic. Compiled code assumes **D = 0**, and the ABI requires it at every call boundary.

**Control flow**
- Unconditional: `JMPR rel8`, `JMP NN`, `JMP (BC)`.
- Conditional **relative** branches exist only for *not zero* (JPNZ), *plus* (JMPP), *no carry* (JPNC). The opposite conditions (JMPZ, JMPN, JMPC) exist only as **absolute** or `(BC)`. Branch selection and relaxation must take this asymmetry into account.
- `JMP (BC)` and `JSR (BC)` **read the target from memory at BC**; they don't jump to BC itself. An indirect call loads BC with the address of a variable holding the function pointer.
- Conditional calls (JSRZ/JSNZ/...) exist and can be used as an optimization.
- JSR pushes the return address high byte first, so it lands little-endian on the stack. IRQ/NMI/BRK push PC, P, A, B, C. RTI restores them. **DD and EE are not saved by hardware.**

**Cost model (cycles = 2 clock steps)**: register, immediate and `(BC)`/`(DD)` operations take 2 cycles; absolute takes 4; push/pull takes 3; JSR takes 5 (abs) or 4 (rel); RTS takes 2; a relative branch takes 2. Short and indirect forms are cheap, and absolute memory is twice as expensive. This favors keeping pointers in BC/DD and values in A/B/C.

---

## 2. Target platforms

The CPU-specific parts (codegen, ABI, ELF) are shared. Each platform adds a linker script, startup code, headers, and the parameters of its banking hardware (section 7).

### 2.1 MiSTeRocket (primary)
Source: `misterocket/docs/IO.md` and `docs/ARCHITECTURE.md`.
- **Program format**: a raw `.R88` binary with no header. Byte *n* of the file is loaded at **physical SDRAM address *n*** (up to 32 MB). The CPU starts at **`$0000`**; the hardware answers the reset-vector fetch. The program sets SP itself and writes its own IRQ/NMI vectors to `$FFFA-$FFFD` (ordinary RAM in slot 7).
- **SDRAM not covered by the file is not cleared.** The OSD **Reset** restarts at `$0000` *without reloading the file*, so initialized data the program changed stays changed.
- **MMU**: the 64 KB CPU space is eight 8 KB slots. Slot *n* shows the page in the 16-bit register `MMU_SLOTn` at `$FE00 + 2n`. Pages `$0000-$0FFF` are SDRAM (page × `$2000` = physical address). Pages `$8000+` are VRAM, Save RAM, VDP tables and the disk buffer. At reset, slots 0–7 show pages 0–7, so the first 64 KB of the file appears flat. The I/O page `$FE00-$FEFF` always sits on top of slot 7.
- **SDK memory map**, which the default C layout follows so C and SDK code can be mixed: program `$0000-$DFFF`, RAM `$E000-$FDFF` (variables up, stack down from `$FE00`), pseudo-registers R0–R15 at `$FF00-$FF1F`, SDK workspace `$FF20-$FFF9`, vectors `$FFFA`. The SDK borrows **slot 6** as a temporary window and always restores its page.

### 2.2 Rocket88 Computer (Cyclone IV board)
64 KB flat RAM, plus a 16 KB bank window at `$8000-$BFFF` selected by `BANK` (`$FE48`), with boot RAM and vectors at the top. It gets its own linker script and startup code. Its banking fits the same model as section 7 (one window, 16 KB pages, an 8-bit page register).

Nothing can load a program into its SDRAM yet: the FPGA loads the 4 KB boot RAM (`$F000-$FFFF`, less the I/O page) from `boot.mem` when it is configured. So `r88computer.ld` puts the program there, as a ROM: code, constants and `.data`'s initial values in `$F000-$FDFF` (and `.text.boot_hi.*` in `$FF20-$FFF9`), `.data`, `.bss` and the stack in SDRAM below the bank window, and the pseudo-registers at `$FF00`, as on MiSTeRocket. An SDRAM layout, flat and banked, comes when there is a loader.

### 2.3 Generic ROM / bare system
A linker script that places code in ROM with a `.vectors` section at `$FFFA`, for custom boards and the Verilog testbench. Execution starts at the reset vector.

---

## 3. Toolchain architecture

Both GCC and Clang need an assembler, a linker and binary utilities that understand relocatable objects. The existing `r88asm` writes flat images (bin/hex/mem). It has no sections, no relocations and no separate compilation, so it cannot be the back end of a C toolchain without major changes.

**Decision (proposed): port GNU binutils first, and make the ELF definition shared between all tools.**

```
           C/C++ source
         ┌──────┴──────┐
     r88-elf-gcc     clang --target=r88
         │                 │
    cc1 → .s          LLVM MC ──────────────┐ (integrated assembler)
         │                 │ (or -fno-integrated-as)
         └──► r88-elf-as ◄─┘                │
                 │  ELF32 .o  ◄─────────────┘
                 ▼
     r88-elf-ld (GNU ld)  [ld.lld later, optional]
                 │  ELF executable (VMA = CPU address, LMA = physical/file address)
                 ▼
  r88-elf-objcopy -O binary → game.R88   (file offset = LMA = SDRAM address)
                  -O ihex | verilog      (ROMs, FPGA .mem images)
```

- **binutils** (gas, ld, objdump, objcopy, readelf, nm, size) is needed for GCC anyway, and both compilers can use it.
- **LLVM** gets its own MC layer (an integrated assembler and disassembler) that writes *the same* ELF relocations. Clang links with GNU ld at first. An LLD port is optional and comes later.
- **`.R88` files need no new tool.** `objcopy -O binary` writes from the lowest load address (LMA) with file offset = LMA − lowest. The MiSTeRocket linker script puts `_start` at LMA 0, so file offset = SDRAM address exactly, banks included (section 7).
- **r88asm stays** as the hobbyist and ROM assembler. The instruction syntax of gas is kept identical to r88asm (section 5), so hand-written routines move between the two with only directive changes. The MiSTeRocket SDK is written for r88asm, and section 11.4 covers how C programs use it.

---

## 4. Object format: ELF for Rocket88

Written out in full, with the numbers, in [ELF.md](ELF.md) (draft v0, frozen at the end of M2).

- ELFCLASS32, ELFDATA2LSB, `e_machine = EM_R88` = `0x5288` (unregistered; ELF.md).
- **Addresses**: a section's VMA is the address the CPU sees. Its LMA is the **physical address in the load image** (the SDRAM address on MiSTeRocket). They differ for banked code (section 7). ELF32 addresses are 32 bits wide, so far data can have VMA = LMA above `$FFFF`.
- `e_flags`: bits 0–7 hold the **ISA extension set** the object needs (all zero for the base ISA; section 6.6). The linker ORs them together, and a loader or emulator can refuse an image that needs extensions the CPU doesn't have.
- Sections: `.text`, `.rodata`, `.data`, `.bss`, `.text.bank<P>`/`.rodata.bank<P>` (banked, section 7), `.far.rodata`/`.far.data` (far data, section 7), `.vectors` (ROM platforms only), `.init_array`/`.fini_array`, `.r88.callgraph` (section 8.3).

**Relocations (first set)**

| Name | Size | Calculation | Used by |
|---|---|---|---|
| `R_R88_NONE` | – | – | |
| `R_R88_8` | 8 | S + A (must fit in 8 bits) | `.byte sym` |
| `R_R88_16` | 16 | S + A (must fit in 16 bits); the bank stub's address if S is a banked function | absolute data operands (`LDA NN`), `.word` |
| `R_R88_CALL16` | 16 | S + A, or the bank stub's address if S is in a bank other than P's | `JSR NN`, `JMP NN` and their conditional forms |
| `R_R88_LO8` | 8 | (S′ + A) & 0xFF, S′ as for `R_R88_16` | `lda #lo(sym)` |
| `R_R88_HI8` | 8 | ((S′ + A) >> 8) & 0xFF | `ldb #hi(sym)` |
| `R_R88_PCREL8` | 8 | S + A − P, must fit −128…127, with A = offset − 1 (relative to the next instruction); an error if S and P are in different banks | `JMPR`, `JPNZ`, `JSRR`, … |
| `R_R88_32` | 32 | S + A | DWARF, far pointers (section 7.3) |
| `R_R88_PAGE16` | 16 | PAGE(S + A) | `.word page(sym)`: the bank page that holds a symbol |
| `R_R88_PAGE_LO8` | 8 | PAGE(S + A) & 0xFF | `lda #lo(page(sym))` |
| `R_R88_PAGE_HI8` | 8 | PAGE(S + A) >> 8 | `lda #hi(page(sym))` |
| `R_R88_RELAX` | – | marker | optional linker relaxation (JMP→JMPR, an absolute JMPZ → an inverted JPNZ skip) |

PC-relative offsets are relative to the *next* instruction. Every relative instruction is 2 bytes with the offset last, so the offset byte is at P and the next instruction at P + 1; the assembler puts that −1 in the addend.

`PAGE(x)` is (LMA(x) − `__bank_page_base`) >> `__bank_page_shift`. `LMA(x)` is the load address of x: the output section's LMA plus x's offset in it. The base and shift are absolute symbols that the platform's linker script defines, so the same objects work on every platform:

| Platform | `__bank_page_base` | `__bank_page_shift` | |
|---|---|---|---|
| MiSTeRocket | 0 | 13 | 8 KB pages: page *n* is SDRAM `n × $2000` |
| Rocket88 Computer | `$8000` | 14 | 16 KB banks: bank *n* is SDRAM `$8000 + n × $4000` |

---

## 5. Assembly syntax

- **Instructions and operands match r88asm exactly**: `lda #5`, `lda b`, `lda (bc)`, `sta (dd)`, `inc bc`, `jmpr label`, `jsr (bc)`, with zero-mode selection for `#0`.
- **Directives are GNU style**: `.section`, `.globl`, `.type`, `.size`, `.byte`, `.word`, `.2byte`, `.4byte`, `.zero`, `.balign`, `.cfi_*`, `.file`/`.loc`. r88asm's `.org` (absolute placement) is replaced by sections plus the linker script.
- **Byte and page selection**: `lo(expr)`, `hi(expr)` and `page(sym)`, which map to the relocations in section 4. r88asm's `sym.low`/`sym.high` don't fit gas, because `.` is a legal symbol character.
- **Numbers**: accept `$FF`, `%1010` and `'A'` as well as `0xFF`, so existing code assembles.
- **r88asm's byte selection**: `sym & $FF` and `sym >> 8` mean `lo(sym)` and `hi(sym)` when `sym` is relocatable (an address isn't known until link time, so GNU as couldn't otherwise work them out).
- The **LLVM AsmParser and gas parse the same syntax**, and the same golden test files run through both (section 12).

---

## 6. C data model and ABI

**Frozen as v0 and written out in full in [ABI.md](ABI.md)**, which both compilers must follow bit for bit, and which governs where this section is shorter. This section keeps the reasons.

### 6.1 Types
| Type | Size | Notes |
|---|---|---|
| `char` | 1 | **unsigned** (decided) |
| `short`, `int` | 2 | |
| `long` | 4 | |
| `long long` | 8 | |
| data pointers, function pointers, `size_t`, `ptrdiff_t` | 2 | `size_t` = `unsigned int` |
| `__far` pointers | 4 | Section 7.3 |
| `float` | 4 | IEEE 754 binary32, software |
| `double`, `long double` | 8 | IEEE 754 binary64, software (decided) |

- Little-endian. **All alignments are 1.** The bus is 8 bits wide and nothing is gained by padding.
- `__R88__` and `__rocket88__` are predefined, plus a platform macro (`__MISTEROCKET__`, …) chosen by `-mboard=` (section 11).
- **Use `float`.** 64-bit double keeps C conforming, but every double operation is a multi-byte software routine that is several times the size and cycles of the float version. The documentation and examples will use `float` and the `f` functions (`sinf`, `sqrtf`), and recommend `-Wdouble-promotion` to catch accidental promotion. GCC users can also use `-fsingle-precision-constant` (Clang has no equivalent, so write `1.0f`). A 32-bit-double mode (`-mdouble=32`, as AVR has) is possible later but is not planned, because it would need a second multilib.

### 6.2 Register roles
This adopts the MiSTeRocket SDK convention (`misterocket/sdk/README.md`, "Calling Convention").

| Register | Role |
|---|---|
| A, B, C (BC), DD, EE | Arguments and results, caller-saved |
| P (flags) | Caller-saved. D must be 0 at every call and return. |
| R0–R7 (`__r0`…`__r7`) | Pseudo-registers: arguments, caller-saved |
| R8–R15 (`__r8`…`__r15`) | Pseudo-registers: **callee-saved** |
| SP | Callee-preserved |

**Pseudo-registers** are sixteen 16-bit variables, low byte first, named by the global absolute symbols `__r0`…`__r15`. The linker script defines them, at `$FF00 + 2n` on MiSTeRocket, the same addresses as the SDK's R0–R15. Seven bytes of real registers are not enough for either register allocator, and these give both compilers 32 more bytes to allocate. This is the same idea as zero-page registers on the 6502, but there is no zero page here, so they cost the same anywhere (4 cycles, 3 bytes per access).

### 6.3 Calling convention
These are the SDK rules, extended for types and cases the SDK doesn't use.

- **Places**, in order: **A** (8-bit arguments only), then **BC, DD, EE, R0, R1, … R7** (16 bits each).
- **Each argument, left to right, takes the first free place that fits.** An 8-bit argument in a 16-bit place uses the low byte (C for BC). Examples from the SDK: `f(uint8_t n, void *p)` → n in A, p in BC; `f(void *p, void *q, uint8_t n)` → p in BC, q in DD, n in A; `f(uint8_t a, uint8_t b)` → a in A, b in C.
- *Extension*: a **32-bit** argument takes the next **two** free 16-bit places, low word first. A **64-bit** argument takes four. An argument that doesn't fit in the places left goes on the stack, and so do all the arguments after it.
- *Extension*: **structs and unions** of 1 or 2 bytes are passed like integers of that size. Larger ones are passed **by reference to a copy the caller makes**, and the pointer takes a 16-bit place.
- *Extension*: **stack arguments** are pushed right to left, so the first one ends up at the lowest address, and **the caller pops them**. In **variadic** functions, the named arguments follow the rules above and the variadic arguments always go on the stack.
- **Results**: 8-bit in A. 16-bit in BC. 32-bit in BC (bits 15–0) and DD (bits 31–16). *Extension*: 64-bit in BC, DD, EE, R0 (low to high). `float` is returned like a 32-bit integer and `double` like a 64-bit integer. Structs of 1–4 bytes are returned like integers. Larger structs are returned through a hidden pointer that the caller passes as an implicit first argument, so it takes BC.
- **Carry as a failure result**: some SDK routines report failure in the carry flag, which C can't see. Each gets a **wrapper** in libmisterocket that calls it and returns the carry as a `bool` (true for success): `disk_read_ok`, `disk_write_ok`, `disk_wait_ok`, `save_check_ok`. The compilers need no special support. The wrappers are 4–7 bytes each and cost one extra `JSR` (section 11.4).

### 6.4 Stack frames
Two frame kinds share the ABI:

1. **Dynamic frames (baseline, always correct).** Locals live on the hardware stack. Prologue: `lbcs` → subtract the frame size from BC → `lds bc`. To reach slot *k*, form BC = SP + *k* (`lbcs`, then an 8-bit add with carry into B), then use `(BC)`. Many accesses in a row reuse BC or DD with INC/DEC instead of forming the address again. This supports recursion and reentrancy. Clang calls `__r88_ldf`/`__r88_stf` (`runtime/frame.s`) for a slot when that is shorter.
2. **Static frames (optimization, section 8.3).** Locals live at link-time-assigned addresses and are reached with absolute addressing or a constant BC. This is only valid for functions that are proven not recursive and not reentrant.

There is no dedicated frame-pointer register. When one is needed (VLAs, `alloca`), it is kept in a callee-saved pseudo-register (R8–R15).

### 6.5 Interrupts
- **SDK dispatch (recommended on MiSTeRocket).** The SDK's IRQ and NMI dispatchers save DD, EE and R0–R7 (the CPU saves A, B, C and P), and call handlers as ordinary subroutines. So **a plain C function can be installed with `irq_set`/`nmi_start`** with no attribute.
- **Raw vectors** (`__attribute__((interrupt))`): for programs that don't use the SDK, and for ROM platforms. The compiler saves DD, EE, every pseudo-register the handler uses, and, if the handler calls anything, R0–R7 as well. It clears D and ends with RTI.
- **Interrupts and banking**: a handler may run while a bank window shows any page. Handlers that map a window or call banked code must save and restore that slot's page, as the SDK does (section 7.2).

### 6.6 ISA versions and extensions
- The baseline is `-mcpu=rocket88`: ROCKET88 v1.0 beta 2's opcode table, with the overflow flag and its instructions (beta 1 cores aren't supported). Future instructions will use opcodes that are NOPs now, and each one becomes a **feature** (`-mr88-<ext>` in GCC, `+<ext>` in LLVM `-mattr`), recorded in `e_flags` (section 4).
- So that old binaries keep working on extended CPUs, **the compilers and runtime emit only `$00` as NOP**, never the alternate NOP opcodes. The disassemblers show alternate NOPs as `.byte $xx  ; nop` so any that appear stand out.
- Opcode tables in both backends are generated from one shared description in this repo (`isa/opcodes.tsv`, made from the `rocket88` docs), so a new instruction is added in one place.

---

## 7. Banked memory

The aim is to support MiSTeRocket programs larger than 64 KB from the first release: code, constant data and assets in SDRAM beyond the flat first 64 KB. The model is general (windows, pages, page registers), and the platform supplies the parameters.

### 7.1 Memory layout (MiSTeRocket)
The windows follow the MiSTeRocket docs. Slot 6 is the SDK's window (`SDK_WINDOW_SLOT`): SDK routines map other pages there for a moment and put the page back. Slot 7 holds the workspace and vectors and is never remapped. The far-data helpers (section 7.3) use slot 6 the same way. The code window is slot 5. The MiSTeRocket docs say only that slots 0–6 are the program's to remap, so the code window is this design's choice.

The **main code bank** is everything the reset mapping shows and the program never remaps: slots 0–4, plus slot 6 for code. Boot code and the most-called routines go there (section 7.2).

| CPU range | Slot | Small program (default banks) | Large program (banked) |
|---|---|---|---|
| `$0000-$9FFF` | 0–4 | Program image: code, rodata, data | Main code bank: boot code, hot routines, rodata, data, bank stubs |
| `$A000-$BFFF` | 5 | Program image | **Code window**: one code bank at a time |
| `$C000-$DFFF` | 6 | **SDK window**, and code (see below) | Same, also the far-data window |
| `$E000-$FDFF` | 7 | `.bss`, heap, stack (top `$FE00`) | Same |
| `$FF00-$FF1F` | 7 | `__r0`…`__r15` (the SDK's R0–R15) | Same |
| `$FF20-$FFF9` | 7 | SDK workspace (reserved even without the SDK) | Same |

**Code can go in slot 6, but data can't.** A routine that opens the window maps another page there and puts slot 6's own page back before it returns. Code in slot 6 can therefore call it, and execution comes back to the right code. Two things can't live there:
- **Data.** Data in slot 6 that is passed by pointer to a window-using routine would be hidden while that routine reads it. The compiler can't tell what a pointer points to, so all data stays out of slot 6.
- **Code that runs while the window is open.** This means:
  - the routines that open the window (marked as such by libmisterocket, the far-data helpers and r88rt);
  - interrupt handlers and everything they call, since an IRQ can arrive while the window is open;
  - functions those routines call back.

  The packer keeps all of that out of slot 6.

So a flat program can have 48 KB of anything plus 8 KB more of code, 56 KB in all, which is what a hand-written SDK program gets.

### 7.2 Banked code: automatic from the start
The compilers don't need to know about banks. Banking happens at link time, and **any function can be placed anywhere**, apart from the few placement rules below:

- **Small programs just use the default banks.** If the program fits in the flat layout, the linker maps it the way the core leaves the MMU at reset. That means no stubs and no runtime cost, and nothing changes for the programmer.
- **Larger programs are packed automatically.** Every function is in its own section (`-ffunction-sections` is the default for this target). When the program doesn't fit, the driver runs the **bank packer** (`r88-bank`) between compiling and linking. It reads the objects' sections, relocations and `.r88.callgraph` notes, and decides where every function goes:
  - **The main code bank** gets the boot code first: the entry at `$0000`, crt0 or `_sdk_start`, and everything they call before `main`.
  - **Then it gets the most commonly called routines.** These are ranked by estimated call frequency per byte. By default the estimate comes from the compiler, which records each call site's loop depth in `.r88.callgraph`. A profile can replace it: a run under mremu, which will count calls (`-mbank-profile=`, M7).
  - **Hot routines repay the space:** a call within the main bank costs nothing extra, and they are called from everywhere.
  - **Everything else goes into 8 KB banks.** Callers are grouped with their callees, heaviest call edges first, so few calls cross banks.
  - **What must be in the main bank:** the bank stubs and the bank-call routine, the entry code, raw `interrupt` handlers (their `RTI` can't return through a stub), and all data. Data stays there in v1, because a pointer to banked data would go stale when another bank is mapped.
  - **Handlers can be anywhere:** C interrupt handlers installed through the SDK (`irq_set`, `nmi_start`) are ordinary functions called by pointer, so they can be placed anywhere.
  - **Output:** the linker script to link with: the board's flat script if the program fits, or else its banked template with an output section `.bank<P>` for each code bank, naming the input sections in it. Everything not named stays in the main bank.
  - **Sections joined by a relative branch** (`R_R88_PCREL8` from one to another) are placed together, in their input order.
  - **The packer today** (`bsp/r88-bank`, M2) works from the objects alone: it counts call sites instead of reading `.r88.callgraph`, which waits for the compilers, and takes a profile as lines of `count symbol`. It doesn't put code in slot 6 yet, so a banked program's main bank is `$0000-$9FFF`: that needs the window-using routines to be marked, in libmisterocket and the far-data helpers. A raw interrupt handler that the program installs itself (rather than in `.vectors`) must be kept in the main bank with `.text.fixed.*` until the compilers mark them.
- **Banks**: bank *P* is physical page *P* (8 KB), with *P* ≥ 8, after the flat image. Its output section has **VMA = the code window** (`$A000`) and **LMA = P × `$2000`**, so `objcopy -O binary` puts it at its offset in the `.R88` file.
- **Calls across banks go through stubs the linker makes**, like the long-branch veneers other ports generate. The compiler emits a plain `JSR` with `R_R88_CALL16`. When the target is in a bank and the call site is not in that same bank, ld redirects the call to a stub in the main code bank (`.bank_stubs`), one stub per banked function that needs one.
  - **What a stub does:** it saves the code window's page, maps `page(callee)`, calls the function, restores the page and returns. ld writes the stubs itself, so no runtime library is needed: 80 bytes of shared save and restore code, then 15 bytes per stub (ELF.md gives the layout). The board's linker script names the page register (`__bank_select`), so the same ld serves MiSTeRocket's 16-bit MMU slot and the Rocket88 Computer's 8-bit `BANK` register.
  - **What it preserves:** every argument and result register (A, BC, DD, EE, R0–R7) and the flags (the carry carries SDK results), so the calling convention is unchanged.
  - **No fixed temporaries:** a stub keeps all its state on the stack, so it is reentrant. An IRQ or NMI handler can call banked code even if it interrupted a stub, and so can a handler that is itself banked.
- **Function pointers** to banked functions get the stub's address (`R_R88_16`/`LO8`/`HI8` against a banked function always resolve to its stub), so all function pointers stay 16-bit, work with `JSR (BC)`, and work from any bank.
- **Overrides**: `__attribute__((fixed))` puts a function in the main code bank, and `__attribute__((bank(P)))` pins one to a bank. Both only label the section, `.text.fixed.<fn>` and `.text.bank<P>.<fn>` (assembly code uses the same names), and the packer obeys them. They are for when the estimate is wrong and a profile isn't worth it. The compilers also put any function with stack arguments in `.text.fixed.<fn>`, since a stub's state would sit between its caller's stack arguments and its return address, and reject `bank(P)` on one (ABI.md 3).
- **The linker checks what it can't fix**: a relative branch or call (`R_R88_PCREL8`) from one bank to another is an error, and so is a reference into a bank from outside it that a stub can't fix, such as the address of data in a bank. ld names the place and the target. The compilers only emit relative branches within a function.

### 7.3 Far data
- **`__far` qualifier** (a GCC named address space, and a Clang `address_space(1)` with a `__far` macro): a 32-bit pointer holding a **linear address = page × `$2000` + offset**. For SDRAM, that is the physical address. Pages `$8000+` (VRAM, Save RAM, …) get linear addresses ≥ `$1000_0000`, so a far pointer can reach anything the MMU can map, and ordinary pointer arithmetic crosses page boundaries correctly.
- **Far objects** (`__far const uint8_t level1[] = {…}`) go in `.far.rodata`/`.far.data`, with **VMA = LMA = their linear address** above the first 64 KB. A far pointer to one is a plain `R_R88_32`, so no special relocation is needed. The CPU never touches these sections at their VMA.
- **Access** goes through runtime helpers (`__far_read8/16/32`, `__far_write8/16/32`) that map the page into the data window, access it, and restore the window's previous page, so they are safe in interrupts and nest with SDK routines. Sequential byte loops can use `<misterocket/far_iter.h>` to map once, walk the window, remap at page crossings, and restore the prior page at the end.
- **Bulk copies** (`memcpy_far`, `memset_far`) use MiSTeRocket DMA through the same mechanism as the SDK's `phys_copy`.

### 7.4 Rocket88 Computer
Same model, with **banked code and far data both in v1**:
- **The window:** there is one 16 KB window at `$8000-$BFFF`, selected by the 8-bit `BANK` register (`$FE48`). Bank *n* is SDRAM `$8000 + n × $4000`, so bank 0 makes the first 48 KB flat. The linker script sets `__bank_page_base = 0x8000` and `__bank_page_shift = 14` (section 4).
- **The main code bank** is `$0000-$7FFF` plus the top of memory, and code banks are banks 1–255.
- **Not yet:** this needs programs in SDRAM, which wait for a loader (section 2.2). ld's stubs already handle the 8-bit `BANK` register (`__bank_select_width = 1`).
- **Code and far data share the window.** The far-data helpers (in the main bank) save `BANK`, map the data, access it, and map the caller's code back before they return, so banked code can use far data. The MiSTeRocket iterator API in section 7.3 does not support banked code on this board.

---

## 8. Code generation strategy

### 8.1 Lowering principles
- **Legal type is i8 only.** i16, i32 and i64 are split into bytes. Pointers are i16 but can only be *used* through BC (or DD for A loads and stores), so pointer values are materialized into BC late, just before use.
- **Two register classes are central**: `Acc` = {A}, which every ALU result must pass through, and `Ptr` = {BC} (plus DD for some uses). B and C are 8-bit registers that overlap Ptr, which constrains allocation: a pointer in BC means B and C are not free.
- **Flags are a real register (P)**. A signed compare is a subtraction, then `jpvc` over `xor #$80`, which leaves the answer in S (before beta 2 added V, both sides were XORed with `$80` and compared unsigned). The backend tracks the inverted carry senses of SUB and CP*. Because `char` is unsigned, most byte compares are cheap unsigned ones.
- **Branches**: choose the condition polarity that has a relative form (NZ, P, NC). Otherwise emit the absolute form, or invert it and skip over a `JMP`. Branch relaxation runs after layout.
- **Multiply, divide, modulo, variable shifts, and 16/32-bit compares beyond simple cases** become runtime library calls (section 11) with libgcc-compatible names (`__mulhi3`, `__udivhi3`, …). Constant shifts are unrolled.
- **Peepholes**: `lda #0` → `ldaz` (the assembler already does this), flags reused from loads (loads set S/Z), the `INC (BC)` read-modify-write, conditional JSR, and `JPNZ` loops on `DEC B`.

### 8.2 Example lowering
`*p += x;` with `p` (an `unsigned char *`) in BC and `x` in A:
```
    add (bc)     ; A = x + *p        2 cycles
    sta (bc)     ;                    2 cycles
```
The same code with `p` spilled to a pseudo-register shows why argument and pointer placement matters:
```
    ldb __r4+1   ; 4
    ldc __r4     ; 4
    add (bc)     ; 2
    sta (bc)     ; 2
```

### 8.3 Static frame overlay (later phase, both compilers)
SP-relative access costs about 8–12 cycles of address formation, so static frames are the biggest performance lever. They need whole-program knowledge:

- **LLVM**: do it in the backend under LTO, as llvm-mos does. The call graph is visible, and recursion and interrupt-reachability can be checked.
- **Toolchain-neutral alternative (preferred for GCC)**: each object records per-function frame size and direct callees in `.r88.callgraph`. The linker, or a pre-link step in the driver, builds the call graph, rejects cycles and functions reachable from both main and an interrupt, and assigns overlapping frame addresses (`__frame_<fn>`). Functions whose address is taken get unique frames. Functions in a recursive cycle must use dynamic frames (`__attribute__((reentrant))`, or `-mno-static-frames` for the whole program).
- Static frames live in fixed RAM (`$E000-$FDFF` on MiSTeRocket), never in a bank window.

---

## 9. LLVM/Clang backend

- **Target name and triple**: `r88`, triple `r88-unknown-none-elf` (with a `rocket88` alias). Start as an *experimental target* (`LLVM_EXPERIMENTAL_TARGETS_TO_BUILD=R88`).
- **Instruction selection: GlobalISel.** With i8 the only legal integer type and 16-bit pointers that cannot live in a general register class, SelectionDAG legalization fights the target. llvm-mos showed GlobalISel works for a similar ISA, and its legalizer can split wide operations into byte chains with explicit carries.
- **Components, in build order**:
  1. `R88RegisterInfo.td` (A, B, C, BC, DD, EE, SP, P, and `R0…R15` as physical registers mapped to memory and expanded after register allocation), `R88InstrInfo.td` (encodings generated from `isa/opcodes.tsv`), and features for ISA extensions.
  2. MC layer: `R88MCCodeEmitter`, `R88AsmBackend` (fixups → the relocations in section 4, including `PAGE`, with relaxation), `R88ELFObjectWriter`, `R88AsmParser`, `R88Disassembler`, `R88InstPrinter`. This gives `llvm-mc` and `llvm-objdump` that agree with gas.
  3. CodeGen: CallLowering (section 6.3), Legalizer, RegBankSelect (trivial), InstructionSelector, a frame-lowering pass for both frame kinds, branch relaxation, and pseudo expansion for pseudo-register accesses.
  4. Banking: lowering for `address_space(1)` loads and stores to `__far_*` calls, `R_R88_CALL16` on calls, and the `fixed`/`bank` attributes as section names. Stubs and placement are the linker's job (section 7.2).
  5. Clang: `clang/lib/Basic/Targets/R88.{h,cpp}` (data layout `e-m:e-p:16:8-p1:32:8-i16:8-i32:8-i64:8-f32:8-f64:8-a:8-n8-S8`, unsigned `char`, the type sizes from section 6.1, predefined macros, the `__far` keyword) and a driver toolchain (`clang/lib/Driver/ToolChains/R88.cpp`, a small `Generic_ELF` one rather than `BareMetal`, whose multilib and LLD defaults don't fit) with `-mboard=` that finds crt0, the linker script, the bank packer, picolibc and the runtime in a sysroot.
- **Linker**: drive GNU `r88-elf-ld` through `-fuse-ld=` or the toolchain default. LLD support is an optional later milestone.
- **Reference work to study**: llvm-mos (6502, the closest model, with zero-page imaginary registers and static stacks), the in-tree AVR target (address spaces for flash, 16-bit pointers) and MSP430.

## 10. GCC backend

- **Target**: `r88-*-elf`, configured as `--target=r88-elf`, giving `r88-elf-gcc` and so on. Machine files are `gcc/config/r88/{r88.h, r88.cc, r88-c.cc, r88.md, r88-protos.h, r88-opts.h, constraints.md, predicates.md, r88.opt, t-r88}` and `gcc/common/config/r88/r88-common.cc`. `char` is unsigned by default (`DEFAULT_SIGNED_CHAR 0`).
- **Hard registers** (as built in M4): the bytes of BC, DD and EE (numbered so that argument place *p* is register 2*p*, so multi-word values take consecutive registers), the 32 bytes of `__r0`-`__r15`, A, SP, and a soft frame pointer and argument pointer that are always eliminated. Only the `__r` bytes are allocatable: A, BC, DD and EE are fixed, and carry only arguments, results and the work inside one instruction pattern. Each pattern is printed by a routine in `r88.cc` that works through A and BC, as `R88AsmPrinter` does for LLVM, and saves them if they are live after it. There is no CC register: compare and branch are one pattern (`cbranch`), which clobbers A and BC.
- **Register classes**: `GENERAL_REGS` (the `__r` bytes), `BC_REGS`, `DD_REGS`, `EE_REGS`, `ARG_REGS`, `A_REG`, `SP_REG`. A base register is an even `__r` byte pair, so addresses are an absolute address, a pseudo-register, or a pseudo-register plus a constant.
- **Register allocation** is **LRA**. Since every operand is in memory-backed pseudo-registers, the tiny-class problems this section feared don't arise: no secondary reloads and no splitters. GCC splits 32- and 64-bit values into words itself (there are no `movsi`/`movdi` patterns).
- **Banking**: `__far` is a named address space (`TARGET_ADDR_SPACE_*` hooks, as AVR's `__memx`) with 32-bit pointers; a far load or store is a call to `__far_read*`/`__far_write*`, and far variables go in `.far.rodata`/`.far.data`, as with Clang. The `fixed`/`bank(P)` attributes name the function's section through `TARGET_ASM_UNIQUE_SECTION` (function sections are on by default). Stubs and placement are the linker's job (section 7.2): the driver links through `bsp/r88-ld`, which runs `r88-bank` and then `r88-elf-ld`.
- **Prologue/epilogue**: `TARGET_EXPAND_PROLOGUE` for dynamic frames, with outgoing arguments accumulated (`ACCUMULATE_OUTGOING_ARGS`). Static frames come later, through the `.r88.callgraph` mechanism (section 8.3), since GCC has no backend whole-program pass.
- **Attributes**: `fixed` and `bank` (done); `interrupt`, `naked` and `reentrant` to come.
- **libgcc**: `libgcc/config/r88/`. Multiply, divide and modulo for 8 to 64 bits come from this repo's runtime (`libr88rt`, section 11), which Clang uses too, so libgcc leaves its own out (`LIB2FUNCS_EXCLUDE`). libgcc2 is built with 32-bit words, and `lib2HI.c` adds the 16-bit-word functions (16-bit bit counts, 32-bit shifts and compares), as MSP430 does. Float and double come from libr88rt too, hand-written (all but `__powisf2` and `__powidf2`, libgcc2's C): `t-r88` turns fp-bit (`t-fdpbit`) off, and leaves out libgcc2's conversions between floating point and 64-bit integers. (soft-fp was never an option: its bit-fields assume a 32-bit `unsigned`.)
- **Reference ports to study**: AVR (8-bit, i16 int, named address spaces, LRA migration), MSP430, and the unofficial gcc-6502 (memory-backed hard registers).

---

## 11. Runtime, C library and startup

All of this lives **in this repository**, is shared by both compilers, and is built once per compiler from the same sources.

### 11.1 r88rt (`runtime/`)
Hand-written assembly with libgcc names and the section 6.3 convention: 8/16/32/64-bit multiply, divide and modulo, variable shifts, `memcpy`/`memset` fast paths using BC + DD, pseudo-register save/restore for prologues and interrupts, bank stubs and `__far_*` helpers. Clang links it instead of compiler-rt builtins, which assume a 32-bit `int` in places. The SDK's `mul8`/`div16` and r88rt can share implementations, because the conventions match. Soft float is hand-written too, for both compilers (the decision log, 2026-12-07): float and double arithmetic, comparisons and conversions, with libgcc's names, rounding to nearest even with subnormals.

### 11.2 C library
**picolibc** (proposed). It supports GCC and Clang, has 16-bit-`int` targets (AVR, MSP430), and has a small stdio. Only a thin port is needed: `setjmp`/`longjmp`, crt0, and the stdio hooks. On MiSTeRocket, `stdout` writes to the text layer through the SDK binding, or to the semihosting port under the simulator.

### 11.3 Startup and linker scripts (`bsp/`), selected with `-mboard=`
- **`misterocket`** (default):
  - `_start` is at **`$0000`** (VMA = LMA = 0). It runs `lds $FE00`, `cld`, and `sei`, then zeroes `.bss` (SDRAM is not cleared on load).
  - It then copies `.data` from a **pristine load image kept beyond the first 64 KB** (through the data window, or DMA). The OSD Reset restarts at `$0000` without reloading the file, so this gives a clean start every time, and it costs no CPU address space.
  - It writes the IRQ/NMI vectors at `$FFFA`/`$FFFC` to weak default handlers, maps the bank windows to their initial pages, runs `.init_array`, calls `main`, and then `exit`, which halts with interrupts still running, as the SDK does.
  - Linker scripts: `misterocket.ld` (flat) and `misterocket-banked.ld` (section 7.1, generated).
- **`r88computer`**: the Cyclone IV system, a program in its boot RAM (section 2.2): `r88computer.ld`.
- **`rom`**: generic ROM with `.vectors` at `$FFFA` and execution from the reset vector: `rom.ld`, RAM `$0000-$7FFF` and ROM `$8000-$FFFF`, to copy and change for a board.
- Both ROM-style scripts load `.data` after the constants and give its RAM address, load address and size (`__data_start`, `__data_load`, `__data_size`), with `__bss_start`, `__bss_size` and `__stack`, for the startup code to copy and clear.

### 11.4 MiSTeRocket SDK interop (done: `sdk-glue/`)
Because the ABI matches the SDK, C calls SDK routines directly. The SDK is written for r88asm, so **`sdk-glue/tools/convert_sdk.py` converts it to GNU assembler syntax** as libmisterocket's sources. The misterocket repo stays the one source of truth: the converter is rerun when the SDK changes, and `--check` fails in CI if the converted copy is stale.

- **One object per `.ifused` block.** Each block becomes its own file and, once there is an assembler, its own member of `libmisterocket.a`. An archive member is linked only when something uses one of its names. That is what `.ifused` does, and a program's own definition of a name still keeps the library's out.
- **Workspace and settings.** The workspace (`$FF00-$FFF9`) becomes absolute symbols. Settings (`SDK_STACK`, `TEXT_LAYER`, …) keep their `.ifndef` defaults. A program that needs other settings builds its own copy of the library with `--defsym NAME=value`, and passes the same values to C as `-DNAME=value`. r88asm programs instead set them in the program, before the SDK files are included.
- **What the conversion changes:**
  - `.low`/`.high` become `lo()`/`hi()`, `$`/`%` numbers become `0x`/`0b`, and character constants become numbers.
  - Expressions are parenthesized, because GNU as groups operators differently, and `~x` gets a 16-bit mask.
  - `.byte "…"` becomes `.ascii`, `.word` becomes `.2byte`, and `.res` becomes `.skip`.
  - `.fill` gets GNU's repeat/size/value arguments.
  - Macro parameters become `\name`, macro-local labels become `.Lname\@`, and macro arguments are written without spaces.
- **C headers.** `include/misterocket/io.h` (registers) and `sdk_defs.h` (constants, settings, workspace variables) are generated. `sdk.h` (prototypes) is written by hand, with each argument's register noted; `far_iter.h` provides the opt-in M7 sequential far-data iterator. Wrappers return the carry results as `bool` (section 6.3), and `div8_qr` returns div8's two results as a struct.
- **C name clashes.** The SDK's random number routine is `sdk_rand`, renamed from `rand` in the SDK itself so it can't clash with the C library's `rand`.
- **Startup.** `entry.s` (the jump at `$0000`) and `_sdk_start` start hand-written GNU-syntax programs. For C, crt0 (M5) will do what `_sdk_start` does (stack, RAM clear, vectors, `sdk_rand` seed, frame IRQ) as well as the C runtime's own setup.
- **How it is checked** (`tools/test_conversion.py`), since there is no r88 GNU assembler yet:
  - The converted sources are read back with GNU as's rules and turned into r88asm again (`gas2r88.py`). The rules modeled are its precedence, its `~` and comparison values, macro arguments split at spaces, `.fill`'s arguments and `.ascii` escapes.
  - Every program that uses the SDK (six demos, Klondike, the SDK test and the template) must build **byte-identical** with the original and with the round-tripped SDK.
  - 5,000 random expressions must keep their values.
  - The wrappers run on mremu.
  - With binutils (M2), `tests/link` assembles all of libmisterocket with gas, builds `libmisterocket.a`, and runs a program linked against it on mremu.

---

## 12. Emulator and testing

### 12.1 Emulator
MiSTeRocket's emulator, **mremu** (`misterocket/emu`), runs the tests: there is no separate simulator. Its CPU model, `cpu.c`, has the Verilog core's flags, stack order, interrupt behavior and microcode step counts, and is checked against every example and cycle count in the instruction docs; the rest models the whole system, MMU and 32 MB of SDRAM included, so banked programs run as they will on a MiSTer.
- **Headless test runs**: `mremu --headless --no-save --semihost --frames N prog.R88`. A run of a small program, start to exit, takes about 5 ms. Tests link to ELF and make the `.R88` file with `objcopy -O binary`, as `tests/link` does; a DejaGnu board file does the same.
- **Semihosting** registers in `$FEF0-$FEFF`, the I/O range the MiSTeRocket docs leave "Reserved / debug":

  | Address | R/W | Use |
  |---|---|---|
  | `$FEF0` | W | `putchar`: write a byte to standard output |
  | `$FEF1` | R | `getchar`: the next byte of standard input, `$FF` at the end (read `$FEF2` to tell `$FF` from the end) |
  | `$FEF2` | R | Bit 0: standard input has ended |
  | `$FEF3` | W | `exit`: stop, with this byte as the exit code |
  | `$FEF4-$FEF7` | R | Cycle counter, low byte first. Reading `$FEF4` latches the rest. |

  On the real core, these addresses read 0 and ignore writes, so a test build that runs there just prints nothing. mremu implements them when run with `--semihost` (misterocket `ea490ed`; without the option it matches the core). The cycle counter counts CPU cycles as the instruction docs do (two microcode steps each), not SDRAM wait clocks, and gives benchmarks their cycle counts.
- **Call-count profiles (M7)**: mremu's `--profile FILE` records physical call-target addresses and counts, preserving the active bank for code in overlapping windows. `bsp/r88-profile` resolves those addresses against the linked ELF and writes `count symbol` lines for `r88-bank --profile`. Global/weak functions and uniquely named local functions are resolved; ambiguous local names and non-function targets are ignored, with ambiguous local functions retaining the packer's static call-site estimates.
- **Building it** needs SDL2, even for headless runs; CI installs it (`libsdl2-dev`).
- **Full-system checks** use `mremu --headless` (screenshots, `--event` input) for programs that use video, sound or the SDK.
- **The Rocket88 Computer and ROM layouts** run on the Verilog core's `tb_program.v` testbench under Icarus Verilog (`tests/rom`); mremu models only MiSTeRocket.
- Occasional runs on the Verilog testbenches and real hardware confirm that the emulator matches.

### 12.2 Test layers
1. *Encoding*: one golden file of every instruction and addressing mode, checked by gas, `llvm-mc`, r88asm (bytes must match exactly) and both disassemblers (round trip).
2. *Relocations, linking and banking*: multi-object programs, `PAGE` relocations, generated banked linker scripts, the bank-crossing error, and `.R88` layout (file offset = SDRAM address), checked with objdump and by running on mremu.
3. *Codegen unit tests*: LLVM `lit`/FileCheck tests under `llvm/test/CodeGen/R88`, and GCC `gcc.target/r88` DejaGnu tests.
4. *Execution*: the GCC torture tests (`gcc.c-torture/execute`) through a DejaGnu board file that runs on mremu, the LLVM `test-suite` SingleSource subset, and picolibc's own tests.
5. *ABI conformance*: a generated test matrix (in the style of GCC's `struct-layout-1` and `compat` tests) with three parties: GCC, Clang, and hand-written assembly that follows the SDK convention.
6. *Banking*: programs just under and just over the flat limit (no stubs, then automatic banks), code placed in slot 6, the main bank holding the boot code and the routines the estimate or a profile ranks hottest, calls across many banks, banked interrupt handlers (including an NMI that interrupts a stub), function pointers to banked functions, SDK carry results through stubs, far-pointer walks across page boundaries, and IRQs that fire during bank switches.
7. *System*: C demos (a C port of `hello.asm` and a sprite demo) on mremu headless with screenshot comparison, then on a MiSTer.

### 12.3 CI
GitHub Actions builds from the commits `scripts/forks.txt` pins (`scripts/get-forks.sh` clones them shallow beside the checkout, where the build scripts and tests expect them):
- **Every push and pull request** (`.github/workflows/check.yml`): binutils, mremu and r88asm; the SDK conversion's check and test; the encoding, ELF, link, bank packer and ROM tests; and the SDK package with its PDF, as an artifact.
- **A tag `v*`** (`.github/workflows/release.yml`): `scripts/ci-build.sh` builds each package from nothing: the GCC and Clang toolchains on Linux x64 (Ubuntu 22.04, for an older glibc), macOS arm64 and Windows x64 (MSYS2 UCRT64), and the SDK package. `scripts/test-package.sh` unpacks each toolchain somewhere else, builds `examples/hello.c` and a `printf`/`double` program with it, and runs that on mremu (on Linux). On Linux the codegen and C library tests run with each compiler. Then the archives are published as the tag's GitHub Release. LLVM builds use ccache, kept between runs, as they take hours. Run by hand, the workflow builds and tests without publishing.

Compiler builds are too slow for every push, so a change to a compiler fork is tested by its own build and the suites locally, and by the release workflow run by hand.

---

## 13. Repository layout and upstream strategy

GCC has no out-of-tree backend mechanism, and LLVM experimental targets must be in-tree. So the compiler and binutils sources live in **forks**, and this repo is the umbrella that holds everything compiler-independent and pins the forks.

```
r88-backends/
├── docs/            DESIGN.md (this file), ABI.md, ELF.md, ASM.md, BANKING.md
├── isa/             opcodes.tsv: the one opcode description both backends and gas are generated from
├── runtime/         r88rt: helpers, far access, crt0, setjmp
├── bsp/             per-board linker scripts, the bank packer (r88-bank), headers, startup
│   ├── misterocket/
│   ├── r88computer/
│   └── rom/
├── sdk-glue/        libmisterocket: the SDK converted to gas syntax (tools/convert_sdk.py),
│                    C headers and wrappers, and the conversion's tests
├── libc/            picolibc port files / build glue
├── tests/           encoding goldens, ABI matrix, banking tests, DejaGnu board files
├── examples/        hello.c, the MiSTeRocket hello demo in C
├── .github/         CI: check.yml on every push, release.yml on a tag
└── scripts/         build-binutils.sh, build-gcc.sh, build-llvm.sh, build-runtime.sh, build-libc.sh;
                     forks.txt and get-forks.sh (the other repositories, pinned); ci-build.sh,
                     package.sh, test-package.sh and make-pdf.py (releases);
                     setup-autotools.sh (for changing the forks' configure scripts)
```

- **Forks**: `SlithyMatt/binutils-gdb`, `SlithyMatt/gcc`, `SlithyMatt/llvm-project` and `SlithyMatt/picolibc` on GitHub, beside this repository, at the commits `scripts/forks.txt` pins. Users download a release's toolchain, or clone the forks (`scripts/get-forks.sh`) and build with the scripts.
- **Versions**: each fork's `r88` branch is based on the **newest stable release series**. None of the three projects has LTS releases, so the newest series stands in for one. Today that is:

  | Project | Series | Base | Latest release |
  |---|---|---|---|
  | binutils | 2.47 | `binutils-2_47-branch` | 2.47 |
  | GCC | 16 | `releases/gcc-16` | 16.2.0 |
  | LLVM | 23 | `release/23.x` | 23.1.7 |

  The point releases of a series are merged in as they come out. Each new major series is rebased onto once it has had its first bug-fix release (GCC *N*.2, LLVM *N*.1.x, binutils *N*.1), instead of tracking trunk.
- **Upstreaming is a stretch goal.** binutils is the most realistic target once stable. LLVM expects an active maintainer community before accepting even an experimental target, and GCC expects a maintainer and test results. Plan for long-lived forks, keep target changes inside `*/r88/` directories to keep rebases cheap, and revisit upstreaming after a release.

---

## 14. Integration plan and milestones

Each milestone ends with something runnable. Banking is part of the plan from M0 rather than a later add-on: the ELF and ABI support for it is frozen with v0, binutils supports it in M2, and each compiler supports it in its first usable release.

| # | Milestone | Deliverables | Exit criteria |
|---|---|---|---|
| **M0** | Specs and scaffolding | `ABI.md` (from section 6 and the SDK), `ELF.md`, `ASM.md`, `BANKING.md`, `isa/opcodes.tsv`, repo layout, submodules, CI skeleton | Specs reviewed. EM_R88 value, relocation numbers and the semihosting address picked. |
| ~~M1~~ | ~~Simulator~~ | Dropped: mremu runs the tests (section 12.1) | |
| **M2** | binutils (done) | gas, ld with `PAGE`/`CALL16` relocations, bank stubs and the bank-crossing check, `r88-bank`, the MiSTeRocket, r88computer and ROM scripts, objdump, objcopy to `.R88`, `libmisterocket.a` built from `sdk-glue` | Encoding golden matches r88asm byte for byte. A hand-written multi-file **banked** program links to a `.R88` that runs on mremu. **ABI and ELF frozen (v0).** |
| **M3a** | LLVM MC (done) | Generated encodings, AsmParser, Disassembler, ELF writer | `llvm-mc` output is byte-identical to gas on the golden file, and objects interlink with gas objects. |
| **M3b** | LLVM CodeGen | GlobalISel pipeline, dynamic frames, calls, branches, pseudo-registers, `bank`, `__far`; Clang target and driver | `return 0` → torture-test subset passing at -O0 and -O2. A banked C program runs. |
| **M4** | GCC (done) | `config/r88`, LRA, named address space, `bank`, libgcc, the `r88-elf-gcc` driver | The same subset and banked program pass. Torture-test pass rate tracked in CI. |
| **M5** | Runtime, libc and SDK (done) | r88rt, picolibc port, crt0, float/double, libmisterocket with C (its conversion is done ahead of time) | `printf` hello world and a C port of `demo/hello.asm` run on mremu and a MiSTer, from **both** compilers. |
| **M6** | Interop and conformance (done) | GCC/Clang/assembly ABI matrix, banking stress tests, C++ (freestanding, no exceptions or RTTI to start) | Testing successful: 5,570 checks pass with 0 failures, including 2,615 torture/codegen cases for each compiler, interop, banking, C library and ABI/ELF conformance. |
| **M7** | Optimization (done) | Call-count profiles from mremu for `r88-bank --profile` (implemented), static frame overlay (implemented, opt-in), branch and JMP relaxation (implemented), peepholes (implemented), far-access loop iterator (implemented, opt-in), float routine tuning (implemented), benchmarks (CoreMark-style, Dhrystone, a C game, far access, FP helpers) | Measurable size and cycle wins tracked per commit. |
| **M8** | Debugging (done) | DWARF line tables with 32-bit addresses, call-frame information (verified for both compilers), bank-aware DWARF code addresses, GDB's Rocket88 target (`r88-elf-gdb`, in the release packages) and a GDB stub in mremu (`--gdb PORT`) | Source-level stepping, including in banked code. |
| **M9** | Optional extras (after 1.0) | LLD port, banking data as well as code, Rust via the LLVM target, the first ISA extension once one is defined | As desired. |

**M7 call-count profiling.** Run the representative workload under mremu with `--profile calls.raw`, convert the physical targets using the linked ELF with `python3 bsp/r88-profile prog.elf calls.raw -o calls.txt`, then pass `--profile calls.txt` to `r88-bank`. The raw format keeps bank identity when multiple banks share the same virtual window; the converted profile uses the packer's existing `count symbol` format.

**M7 benchmark baseline (2026-12-09).** These are the initial `-O2` results from the examples in `examples/`, run in mremu with `--headless --no-save --semihost --fixed-random 1`. Iteration counts are the defaults; checksums match across compilers. Record later optimization results with the same options and workload before comparing.

| Workload | Iterations | GCC cycles (per iteration) | Clang cycles (per iteration) | Checksum |
|---|---:|---:|---:|---:|
| CoreMark-style | 10 | 1,368,153 (136,815) | 1,275,490 (127,549) | 84,720,220 |
| Dhrystone-style | 1,000 | 3,732,799 (3,732) | 4,481,715 (4,481) | 1,043,655,195 |

These are project-specific workloads and cycle counts, not official CoreMark or Dhrystone scores. The mremu cycle counter is required; on hardware these examples report it as unavailable.

**Starfall game benchmark reference (2026-12-09, after M7 optimizations 1–3).** The `STARFALL_BENCHMARK=1` mode runs 512 deterministic scripted updates, including game logic, sprite drawing and the HUD. Initialization, input polling and frame waiting are outside the timed loop. Results use `-O2` and mremu with `--headless --no-save --semihost --fixed-random 1`; repeated runs produced the same checksum and cycles:

| Workload | Updates | GCC cycles (per update) | Clang cycles (per update) | Checksum |
|---|---:|---:|---:|---:|
| Starfall game | 512 | 23,459,417 (45,819) | 28,226,645 (55,130) | 848,188,457 |

**M7 optimization 1: byte-sized `__mulhi3`.** When both 16-bit operands fit in one byte, the runtime now uses a byte-wide multiplier loop. The arithmetic codegen tests pass with both compilers, including an added `0xFF * 0xFF` boundary case. Benchmarks use the same `-O2` builds, iteration counts and mremu options as the baseline:

| Workload | Iterations | GCC cycles (baseline → optimized; change) | Clang cycles (baseline → optimized; change) | Checksum |
|---|---:|---:|---:|---:|
| CoreMark-style | 10 | 1,368,153 (136,815) → 1,314,855 (131,485); **−3.9%** | 1,275,490 (127,549) → 1,208,072 (120,807); **−5.3%** | 84,720,220 |
| Dhrystone-style | 1,000 | 3,732,799 (3,732) → 3,732,799 (3,732); **0%** | 4,481,715 (4,481) → 4,439,799 (4,439); **−0.9%** | 1,043,655,195 |

The `.text.__mulhi3` section grows from 109 to 189 bytes (+80); the 32- and 64-bit multiply helper sections are unchanged. The optimization improves CoreMark-style performance for both compilers, with no measured regression in Dhrystone-style performance.

**M7 optimization 2: byte-sized divisor in 16-bit division.** The 16-bit divide/remainder helper now uses a narrower compare-and-subtract path when the divisor fits in one byte. Its remainder retains the ninth bit during shifting; the arithmetic tests include `0x7F1 / 0xFF` to exercise that case. Both compilers pass the arithmetic codegen tests. Benchmarks use the same `-O2` builds and mremu options; the comparison is against optimization 1:

| Workload | Iterations | GCC cycles (before → after; change) | Clang cycles (before → after; change) | Checksum |
|---|---:|---:|---:|---:|
| CoreMark-style | 10 | 1,314,855 (131,485) → 1,314,855 (131,485); **0%** | 1,208,072 (120,807) → 1,208,410 (120,841); **+0.03%** | 84,720,220 |
| Dhrystone-style | 1,000 | 3,732,799 (3,732) → 3,622,841 (3,622); **−2.9%** | 4,439,799 (4,439) → 4,329,841 (4,329); **−2.5%** | 1,043,655,195 |

The `.text.__divmodhi` section grows from 278 to 351 bytes (+73). Dhrystone-style performance improves with both compilers; CoreMark-style is unchanged with GCC and has a 338-cycle (0.03%) increase with Clang.

**M7 optimization 3: 4-bit operands in `__mulhi3`.** When both byte-sized operands are below 16, multiplication now uses an 8-bit result loop; their maximum product is 225. The arithmetic tests include `0xF * 0xF`, and both compilers pass. Benchmarks use the same options; the comparison is against optimization 2:

| Workload | Iterations | GCC cycles (before → after; change) | Clang cycles (before → after; change) | Checksum |
|---|---:|---:|---:|---:|
| CoreMark-style | 10 | 1,314,855 (131,485) → 1,287,095 (128,709); **−2.1%** | 1,208,410 (120,841) → 1,184,130 (118,413); **−2.0%** | 84,720,220 |
| Dhrystone-style | 1,000 | 3,622,841 (3,622) → 3,622,841 (3,622); **0%** | 4,329,841 (4,329) → 4,337,833 (4,337); **+0.2%** | 1,043,655,195 |

The `.text.__mulhi3` section grows from 189 to 243 bytes (+54). CoreMark-style improves with both compilers; Dhrystone-style is unchanged with GCC and regresses slightly with Clang.

**M7 optimization 4: static frame overlays (opt-in).** GCC uses `-mstatic-frames`; Clang uses `-mllvm -r88-static-frames`. Both emit per-function frame and call-graph metadata, and `r88-bank` overlays frames that are not simultaneously live. It rejects recursive static-frame paths, reachable indirect calls, and interrupt-reachable static frames, which include any reached from a function whose address is taken, since it may be a handler (`irq_set`, `nmi_start`). Handlers and what they call must be compiled without static frames. GCC retains dynamic frames for functions with incoming stack arguments, variadic arguments, `alloca`, or an interrupt attribute; Clang retains them for variable-sized frames. Benchmarks use `-O2` and compare against optimization 3 with the same mremu options:

The 12-argument call in `tests/codegen/c/static_frame_args.c` exercises GCC's dynamic fallback and Clang's incoming-stack handling; both variants run under mremu.

| Workload | Iterations | GCC cycles (before → static; change) | Clang cycles (before → static; change) | Checksum |
|---|---:|---:|---:|---:|
| CoreMark-style | 10 | 1,287,095 (128,709) → 1,285,453 (128,545); **−0.13%** | 1,184,130 (118,413) → 1,109,226 (110,922); **−6.33%** | 84,720,220 |
| Dhrystone-style | 1,000 | 3,622,841 (3,622) → 3,677,237 (3,677); **+1.50%** | 4,337,833 (4,337) → 4,308,762 (4,308); **−0.67%** | 1,043,655,195 |
| Starfall game | 512 | 23,459,417 (45,819) → 23,562,489 (46,020); **+0.44%** | 28,226,645 (55,130) → 27,755,060 (54,209); **−1.67%** | 848,188,457 |

Checksums match in every run. Total `.text` bytes (dynamic → static) were GCC 13,495 → 13,443 for CoreMark-style, 12,239 → 12,115 for Dhrystone-style, and 22,771 → 23,063 for Starfall; Clang 17,710 → 17,645, 14,214 → 14,190, and 33,244 → 33,180, respectively. GCC's static overlays reserve 46, 30, and 299 bytes of RAM for these workloads; Clang emitted no non-empty frame sections for them. The results are mixed for GCC and positive for Clang, so static frames remain opt-in.

**M7 optimization 5: relative JMP relaxation.** GCC and LLVM now emit short relative jumps for unconditional local control-flow edges. GAS and LLVM MC keep them short when the target fits in the signed 8-bit displacement and widen them to absolute `JMP` when it does not or when the target cannot be resolved locally. Relative calls similarly widen to absolute `JSR`. Conditional branches without short encodings retain their existing absolute sequences. Tests cover both range boundaries, widening in both directions, unresolved targets and relocations.

Benchmarks use `-O2` with opt-in static frames (`-mstatic-frames` for GCC and `-mllvm -r88-static-frames` for Clang), comparing against optimization 4. They run in mremu with `--headless --no-save --semihost --fixed-random 1`:

| Workload | GCC cycles (before → after; change) | Clang cycles (before → after; change) | Checksum |
|---|---:|---:|---:|
| CoreMark-style | 1,285,453 → 1,280,007; **−0.42%** | 1,109,226 → 1,107,808; **−0.13%** | 84,720,220 |
| Dhrystone-style | 3,677,237 → 3,677,237; **0%** | 4,308,762 → 4,308,762; **0%** | 1,043,655,195 |
| Starfall game | 23,562,489 → 23,560,945; **−0.01%** | 27,755,060 → 27,727,684; **−0.10%** | 848,188,457 |

Checksums and cycle counts matched across repeated runs. Total `.text` bytes (before → after) were GCC 13,443 → 13,435 for CoreMark-style, 12,115 → 12,115 for Dhrystone-style, and 23,063 → 23,055 for Starfall; Clang 17,645 → 17,641, 14,190 → 14,189, and 33,180 → 33,138, respectively. Gains are small but consistent in code size and in two of the three cycle workloads.

**M7 optimization 6: equality-to-zero peepholes.** Both code generators now reuse the flags from loading a byte when comparing it with zero, and compare a 16-bit value with zero by ORing its bytes. The LLVM selector preserves a known zero as an immediate in comparison pseudos; when the value is already in A, the explicit compare remains to avoid relying on stale flags. A focused runtime test covers equality and inequality, both operand orders, and 8- and 16-bit values. The codegen suites each pass 2,619 tests.

Benchmarks use the same `-O2`, static-frame options, and mremu settings as optimization 5, comparing against its results. Checksums match across compilers and repeated runs:

| Workload | GCC cycles (before → after; change) | Clang cycles (before → after; change) | Checksum |
|---|---:|---:|---:|
| CoreMark-style | 1,280,007 → 1,278,597; **−0.11%** | 1,107,808 → 1,107,808; **0%** | 84,720,220 |
| Dhrystone-style | 3,677,237 → 3,668,899; **−0.23%** | 4,308,762 → 4,294,450; **−0.33%** | 1,043,655,195 |
| Starfall game | 23,560,945 → 23,492,207; **−0.29%** | 27,727,684 → 27,550,948; **−0.64%** | 848,188,457 |

Total `.text` bytes (before → after) were GCC 13,435 → 13,431 for CoreMark-style, 12,115 → 12,107 for Dhrystone-style, and 23,055 → 22,951 for Starfall; Clang 17,641 → 17,625, 14,189 → 14,137, and 33,138 → 32,955, respectively. Results are unchanged or improved in every cycle workload, with smaller text in all six builds.

**M7 optimization 7: sequential far-access loops (opt-in).** `<misterocket/far_iter.h>` provides an inline byte iterator that saves the slot-6 page, maps the starting page once, accesses bytes through the mapped window, changes pages only when crossing an 8 KB boundary, and restores the saved mapping at the end. Callers must pair `r88_far_iter_begin` with `r88_far_iter_end` and must not let other code remap slot 6 during the active iteration. This is explicit rather than an automatic compiler loop transform. `tests/codegen/c/far.c` covers reads and writes across a page boundary, mapping restoration, and nested iterators; it passes with both compilers at `-O0` and `-O2`.

The far-access benchmark sums a 4,096-byte far array for eight scans, with the data initialization outside the timed region. Both paths produce checksum 4,177,920. Results use `-O2`, opt-in static frames, and mremu with `--headless --no-save --semihost --fixed-random 1`; repeated runs matched:

| Workload | GCC cycles (per scan; helper → iterator, change) | Clang cycles (per scan; helper → iterator, change) | Checksum |
|---|---:|---:|---:|
| 4,096-byte far-array sum (8 scans) | 22,567,257 (2,820,907) → 7,239,269 (904,908); **−67.9%** | 12,367,934 (1,545,991) → 6,647,631 (830,953); **−46.2%** | 4,177,920 |

The comparison binary contains both implementations, so its total `.text` size is not a before/after size measurement. The iterator is opt-in and adds code only to loops that use it.

**M7 optimization 8: byte-aligned floating-point multiplication.** The single- and double-precision multiply helpers skip eight no-add rounds when the multiplier's low byte is zero, while preserving the remaining bit count. When just one operand has a zero low byte, the helpers order operands to use it as the multiplier. The bit-for-bit `float.c` and `double.c` codegen tests pass with GCC and Clang at `-O0` and `-O2`; the focused run including `far.c` reports six passing tests per compiler.

`examples/fp_bench.c` runs 128 float and 32 double operations per helper. Results below compare the original runtime with the tuned one, built at `-O2` and run in mremu with `--headless --no-save --semihost --fixed-random 1`. Repeated tuned runs matched, and checksums match the baseline:

| Helper | Operations | GCC cycles (before → after; change) | Clang cycles (before → after; change) | Checksum |
|---|---:|---:|---:|---:|
| Float multiply | 128 | 195,197 → 140,521; **−28.0%** | 238,498 → 149,859; **−37.2%** | 1,067,657,687 |
| Double multiply | 32 | 179,577 → 100,929; **−43.8%** | 232,102 → 109,342; **−52.9%** | 1,125,957,983 |

The helper code grows: `__mulsf3` from 511 to 629 bytes (+118), and `__muldf3` from 855 to 1,085 bytes (+230). In the benchmark binaries, total `.text` grows from 17,796 to 18,064 bytes with GCC and from 24,967 to 25,334 bytes with Clang. The cycle gains come with a code-size cost.

**M7 completion assessment (2026-12-09).** All deliverables in the current M7 checklist are implemented and documented, including profiling, opt-in frame overlays and far iteration, branch relaxation, peepholes, benchmarks, and floating-point tuning. The measured cycle and size tradeoffs are recorded above; M7 is complete against this checklist.

**M2 progress.** Done: the `r88` branch of binutils 2.47 with bfd (`elf32-r88`, all ELF.md relocations including PAGE), opcodes (table generated from `isa/opcodes.tsv`, disassembler), gas, ld (a default emulation), readelf and objcopy; `bsp/misterocket/misterocket.ld` (flat); `tests/encoding` (every instruction in every form: gas and r88asm give the same bytes, and objdump's output assembles back to them); and `tests/link` (all of libmisterocket assembles with gas, and a program linked against `libmisterocket.a` runs on mremu with `--semihost`). Also done: bank stubs and the bank-crossing checks in ld, tested by a program with two code banks that runs on mremu while an NMI calls banked code through the stubs (`tests/link/banked.s`). Also done: the bank packer, `bsp/r88-bank`, with the banked MiSTeRocket template; `tests/bank` packs a generated 90 KB program, part of it from an archive, into the main bank and ten code banks, and runs it on mremu. Also done: `bsp/rom/rom.ld` and `bsp/r88computer/r88computer.ld`, tested by `tests/rom`, which runs a program linked with each on the ROCKET88 Verilog core (`tb_program.v`, under Icarus Verilog). Last, ELF and the ABI are frozen as v0 ([ELF.md](ELF.md), [ABI.md](ABI.md)): objects carry the ABI version in `e_flags`, ld enforces the field ranges and flag rules ELF.md gives, and `tests/elf` checks every relocation's number, value and range against it. That completes M2. The port is on the `r88` branch of [SlithyMatt/binutils-gdb](https://github.com/SlithyMatt/binutils-gdb), a fork of the gnutools/binutils-gdb mirror.

**M3a progress.** Done, on the `r88` branch of the llvm-project fork (LLVM 23.1): the experimental `R88` target's MC layer. `isa/gen_llvm.py` writes its instruction table from `isa/opcodes.tsv`. It has an AsmParser for the gas syntax (`$` hex, `%` binary, `lo()`/`hi()`/`page()`, `sym & $FF` and `sym >> 8`, and the Zero forms chosen as gas chooses them, by relaxation when the operand is known only later), an InstPrinter, a Disassembler (the undocumented NOPs show as `.byte`) and the ELF writer, with every ELF.md relocation. `tests/mc` checks that llvm-mc gives the same object as gas (section contents, relocations and symbols) for `golden.s`, every relocation, and every libmisterocket source; that `golden.s` gives r88asm's bytes; that libmisterocket assembled by llvm-mc, linked by GNU ld with programs assembled by gas, runs on mremu (flat and banked); and that llvm-objdump's disassembly assembles back to the same bytes. LLVM's own lit tests are in `llvm/test/MC/R88` and `llvm/test/MC/Disassembler/R88`. Two behaviours follow gas rather than LLVM's ELF defaults: a relative branch to a global symbol in its own section is resolved, since nothing on the Rocket88 can preempt it, and relocations against functions name the function rather than its section. That completes M3a.

**M3b progress.** Done, on the same branch: LLVM's CodeGen for R88 and Clang's support for it.
- *Instruction selection* is GlobalISel. Every value lives in the pseudo-registers `__r0`-`__r15` (`$FF00`, section 6.2), and every selected instruction is a pseudo that `R88AsmPrinter` expands after register allocation into A, BC and memory operations, saving A or BC around the expansion when they hold something live. Multiply, divide and modulo become calls to `__mulhi3`-style helpers (constant powers of two become shifts), as do 32- and 64-bit ones.
- *Frames* are dynamic (section 6.4): locals are on the hardware stack, reached through `lbcs` plus an offset. Calls through pointers push the return address and the target and `rts` to it. Computed `goto` works.
- *Banking*: `__attribute__((fixed))` and `__attribute__((bank(P)))` set the function's section name, and r88-bank does the rest. `__far` is lowered as the decisions table says. A generated program of 150 functions is spread over several code banks by the driver and runs on mremu.
- *Clang*: the target (types, data layout, macros, `__far`), the ABI (section 6.3: aggregates of 2 bytes or fewer in registers, larger ones by address, returns up to 4 bytes in registers), the `fixed` and `bank` attributes, and the driver.
- *Runtime* (`runtime/`): `crt0.s`, and C versions of the helpers (`libcalls.c` for multiply and divide, `string.c`, `far.c`), built with `-Os`, which M5 replaced with hand-written assembly (section 11.1). `scripts/build-runtime.sh` installs them in the sysroot.
- *Fixes to Clang itself*, which a 16-bit target with alignment 1 exposed: `CodeGenTypeCache` kept the pointer size and the pointer alignment in one union, which broke `va_arg` for arguments passed by address; integer-to-pointer coercion used the default address space's pointer width for far pointers; `__builtin_prefetch` assumed 32-bit arguments.
- *Tests*: `tests/codegen` compiles C programs with Clang, links them through the driver, and runs them on mremu with `--semihost` (a test build of crt0 marks a real exit, to tell it from mremu stopping after `--frames`). Its programs are `tests/codegen/c` (arithmetic of every width, calls, structs, function pointers, `switch`, `__far`), the banked program, and the GCC torture tests (`gcc.c-torture/execute`, 1,592 programs, 116 of them skipped for needing a 32-bit `int` and the like) that pass, listed in `tests/codegen/torture.txt`. 1,261 pass at -O0 and 1,332 at -O2. Each compile is limited to 60 seconds and 2 GB, so a compiler bug that loops can't use up the machine's memory.
- *What the torture tests still find* is mostly missing pieces: the C library (`stdio.h` and the rest) and floating point, which are M5; variable-length arrays and `alloca`, which need a frame pointer; vector types; `asm goto`; and GCC extensions (nested functions, `__builtin_apply`). The programs that compile and still fail rely on a 32-bit `int`, on GCC's bit-field semantics, or on undefined behaviour, and fail with the host's Clang too, or don't finish in 30 emulated seconds (`arith-rand` does thousands of 64-bit divisions).

That completes M3b's exit criteria.

**M4 progress.** Done, on the `r88` branch of the gcc fork (GCC 16.2): the GCC backend, libgcc and the driver, built by `scripts/build-gcc.sh`.
- *The port* (section 10): `config/r88` with LRA, the ABI of section 6.3 (the same argument places, sret and by-reference rules as Clang), dynamic frames, `__far` as a named address space, the `fixed` and `bank` attributes, and `-mboard=` with the board macros.
- *libgcc*: libgcc2's 32- and 64-bit functions and the 16-bit-word ones from `lib2HI.c`. Multiply, divide and all of soft float but `__powisf2` and `__powidf2` come from libr88rt.
- *The driver* links through `bsp/r88-ld` (`r88-bank`, then `r88-elf-ld`), with `crt0.o`, `libr88rt.a` and the scripts from GCC's tool directory; `scripts/build-runtime.sh` installs them there, built with GCC.
- *Tests*: `tests/codegen/test_codegen.py --compiler gcc` runs the same programs as for Clang: `tests/codegen/c`, the banked program and the torture tests in `torture.txt`. GCC 16's testsuite lacks 7 of them (they are newer); of the rest, all pass but one, which calls `malloc` with GCC (Clang optimizes the call away) and waits for the C library: 1,254 at -O0 and 1,324 at -O2. Torture tests are compiled as `-std=gnu17`, since GCC 16 defaults to C23.
- *Found on the way, outside the port*: far data in the flat layout ended up after `.data` (with no region, ld put `.far.data` in the first one that fits), and in the banked layout it had no place at all; it now has a `far` memory region in both. ld refused debugging information that refers into a bank; it now gets the address in the bank window. `tests/codegen/c/far.c`'s page-crossing check no longer depends on how variables are laid out.
- *CI* (section 12.3): the release workflow runs the codegen tests with GCC on Linux, and passes. That completes M4's exit criteria.

**M5 progress.** Done.
- *Startup* (`runtime/crt0.s`, section 11.3): crt0 clears `.bss`, copies `.data` (by DMA on MiSTeRocket, from its load image beyond 64 KB, so the OSD Reset starts clean), calls `__r88_board_init`, runs the constructors, and calls `main(0, NULL)` and `exit`. `_exit` stops mremu with the status. Every script has `.init_array`/`.fini_array` (with picolibc's `atexit` table last) and a heap for `malloc` (`__heap_start`/`__heap_end`: on MiSTeRocket, the image's RAM up to `$C000`, or `$A000` banked).
- *libmisterocket for C* (`sdk-glue/glue`): `__r88_board_init` (the workspace cleared, the vectors set to the SDK's dispatchers, `sdk_rand` seeded, the frame interrupt on) and the console `__r88_putc`, which draws on the text layer through `text_putc` and also writes the semihosting port. `scripts/build-runtime.sh` installs `libmisterocket.a` and `<misterocket/*.h>` in both sysroots.
- *picolibc* (`scripts/build-libc.sh`, `libc/stdio.c`): the port is a machine directory (`setjmp`/`longjmp` of SP, the return address and `__r8`-`__r15`) and header entries, on the `r88` branch of [SlithyMatt/picolibc](https://github.com/SlithyMatt/picolibc). It builds with both compilers.
- *Floating point*: float and double (arithmetic, comparisons and conversions) are hand-written and shared by both compilers (`runtime/fadd.s`, `fmul.s`, `fdiv.s`, `fcmp.s`, `fconv.s`, `fpack.s`; `dadd.s`, `dmul.s`, `ddiv.s`, `dcmp.s`, `dconv.s`, `dpack.s`), and pass `tests/codegen/c/float.c` and `double.c` bit for bit with each compiler, besides their own generated tests. Only `__powisf2` and `__powidf2` are C (compiler-rt's for Clang, libgcc2's for GCC). The frame-access helpers (section 6.4) and the hand-written routines took away what didn't fit with Clang: compiler-rt's double routines were 9-12 KB each.
- *Fixes on the way*: Clang crashed on `-g` (debug values on split 32-bit values), on `__builtin_align_up` (`G_PTRMASK`), and on libm's intrinsics (`floor`, `rint`, `isnan`...); 32- and 64-bit shifts by a variable count and `clz` are now calls rather than long inline code; GlobalISel's float comparisons now use the target's result type (an `int`), upstream code. GCC now puts constructors in `.init_array` and jump tables in the function's own section, so a function with a `switch` can be banked. `r88-bank` follows `--start-group`, `--defsym` and ld's other options, and says what fills the main bank when it overflows.
- *Tests*: `tests/libc` runs `printf`, stdio (stdin included), the rest of the library (`malloc`, strings, `qsort`, `setjmp`, constructors, `atexit`) and float `printf` with each compiler at -O0 and -O2, and checks that `examples/hello.c`, the C port of `demo/hello.asm`, draws the same pictures as the assembly demo, frame for frame, with a button and a key pressed. All pass, so the exit criterion holds on mremu for both compilers. On Windows, `examples/hello.c` has been compiled with both compilers, and both builds have been tested successfully on a MiSTer. The float demo has been tested on hardware too, and so has `printf`'s hello world (`tests/libc/c/hello.c`) from both compilers. With that, the exit criterion holds on a MiSTer as well.
- *Runtime helpers*: all hand-written now (section 11.1, and the decision log): soft float, multiply and divide, the string functions, `__far` access, frame access, and for Clang shifts and `clz`. libr88rt has no C left in it but compiler-rt's `__powisf2` and `__powidf2` for Clang.
- *Code size*: Clang spilled constants to the frame and reloaded them, since LLVM won't rematerialize an instruction that defines a physical register and every pseudo declared a def of the flags; the constant loads no longer do. Clang's code, compared with GCC's at -Os: picolibc 1.14 times the size (1.33 before), a sample of the torture tests (every tenth) 0.90 in total but 1.45 in the median, as small functions are still larger, and `tests/codegen/c` with hello 1.15 (0.86 at -O2). The rest of the gap (inlining at -Os, arguments built in pseudo-registers and copied, repeated loads of zero, stack slots reached through `__r88_ldf`/`__r88_stf`) waits for M7.
- *CI and releases* (section 12.3): every push runs the binutils, SDK, link, bank and ROM tests; a tag builds both toolchains for Linux, macOS and Windows and the SDK package, with the API reference for C (`sdk-glue/API.md`) as a PDF, tests them and publishes them. The first full run (by hand, `5bf8f61`) passed on all three hosts: each package works where it was unpacked, and on Linux all 2,613 codegen tests and the C library tests pass with each compiler. The Clang builds take about an hour and a half on Linux and macOS.

**Why binutils before either compiler**: GCC cannot emit objects without gas and ld, and the LLVM MC layer is easiest to verify byte for byte against an independent assembler. Banking also lives mostly in the linker, so it can be tested with hand-written assembly before either compiler exists. **Why LLVM's CodeGen is listed before GCC's**: GlobalISel and the llvm-mos precedent make LLVM the less risky route to a first working compiler, and ABI problems found there are cheaper to fix before the GCC port builds on them. This order can be swapped, or both can run in parallel with more contributors.

---

## 15. Risks and open questions

**Risks**
- **Register pressure** (one accumulator, one pointer). Both register allocators will struggle. Pseudo-registers and late splitting are the mitigation, and GCC's LRA is the highest-risk piece of the plan.
- **Code size and speed of SP-relative frames** until static frames land (M7). Early compiled code will be slow and big.
- **Signed comparisons** cost a few bytes more than unsigned ones (the V fix-up), and comparisons with constants aren't folded into Clang's compare instructions yet. Unsigned `char` helps.
- **Bank stub cost**: a cross-bank call adds 188 cycles to a plain `JSR`/`RTS`, the price of keeping every register and flag and being reentrant. The packer puts the most-called routines in the main code bank and groups callers with callees. A profile, or `__attribute__((fixed))`, corrects it where the static estimate is wrong.
- **The packer is new code** with no direct precedent in GNU ld, and its placement quality decides large programs' speed. It is a separate tool, so it can be improved without touching ld.
- **Far-pointer cost**: every far access maps the window. The loop optimization in M7 matters for asset-heavy games.
- **The ABI depends on the SDK convention**: changes to it in the misterocket repo now affect the compilers. Treat the convention as frozen once `ABI.md` v0 is published, and keep the two in step.
- **Fork maintenance cost** over GCC and LLVM release cycles.

**Open questions**

None at the moment.
