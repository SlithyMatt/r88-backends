# ELF for the Rocket88

**Version 0, frozen 2026-12-06.** This defines the object format that gas, ld, the LLVM MC layer and the tools that read objects (objdump, readelf, `r88-bank`) share, with [ABI.md](ABI.md) for the C ABI. [DESIGN.md](DESIGN.md) sections 4 and 7 give the reasons; this file gives the numbers. `tests/elf` checks gas and ld against it.

**Changes.** v0 can gain things that existing objects don't use: relocations from the reserved numbers, `e_flags` extension bits, sections and symbols. A change to anything here that existing objects use makes a new ABI version (`e_flags` bits 24–31), and ld refuses to link objects of different versions.

## Header
| Field | Value |
|---|---|
| `EI_CLASS` | `ELFCLASS32` |
| `EI_DATA` | `ELFDATA2LSB` |
| `EI_OSABI` | `ELFOSABI_NONE` |
| `e_machine` | **`EM_R88` = `0x5288`** (`'R'`, 88). Not registered: it sits in the range unofficial ports use, like `EM_MOXIE_OLD` (`0xFEED`). If a number is registered later, the old one stays accepted as an alternative. |
| `e_flags` | Bits 0–7: the ISA extensions the object needs, 0 for the base ISA (DESIGN.md 6.6); ld ORs them together. Bits 24–31: the **ABI version**, 0 for v0; ld refuses objects of another version. Bits 8–23: reserved, 0; ld refuses objects that set them. |
| `e_entry` | `_start` |

binutils names the target **`elf32-r88`**, with the architecture `r88` and the configuration triple `r88-elf` (`r88-unknown-elf`). LLVM's triple is `r88-unknown-none-elf`.

## Addresses
A section's **VMA is the address the CPU sees**, and its **LMA is its physical address in the load image**: the SDRAM address on MiSTeRocket, which is also its offset in the `.R88` file. They are the same for everything in the main code bank. Banked code has VMA = the code window and LMA = its page × the page size (DESIGN.md 7.2). Far data has VMA = LMA = its linear address (DESIGN.md 7.3), which can be above `$FFFF`.

Symbol values are VMAs. ELF32 addresses are 32 bits, so a far object's address fits.

At final link, `R_R88_32` relocations from DWARF sections to code use the code's LMA, so code addresses are unique across banks. Data addresses and ELF symbol values remain VMAs. A debugger combines the CPU-visible PC with the current MMU page to look up the corresponding DWARF address.

## Relocations
Relocation sections are **`SHT_RELA`**. In the table, S is the symbol's value (its VMA), A the addend and P the address of the field being relocated. **LMA(x)** is x's load address: its output section's LMA plus x's offset in that section. **S′** is S, unless S is a banked function called from outside its bank, in which case it is the address of that function's bank stub (DESIGN.md 7.2).

| # | Name | Field | Calculation | Overflow check | Made by |
|---|---|---|---|---|---|
| 0 | `R_R88_NONE` | – | – | – | |
| 1 | `R_R88_8` | byte | S + A | fits in 8 bits, signed or unsigned | `.byte sym` |
| 2 | `R_R88_16` | word | S′ + A | fits in 16 bits, signed or unsigned | absolute operands (`lda sym`), `.2byte sym`, `.word sym` |
| 3 | `R_R88_CALL16` | word | S′ + A | as `R_R88_16` | `jsr`, `jmp` and their conditional forms |
| 4 | `R_R88_LO8` | byte | (S′ + A) & `$FF` | none | `#lo(sym)`, `.byte lo(sym)` |
| 5 | `R_R88_HI8` | byte | ((S′ + A) >> 8) & `$FF` | none | `#hi(sym)`, `.byte hi(sym)` |
| 6 | `R_R88_PCREL8` | byte | S + A − P | −128…127 | relative branches and calls that remain short |
| 7 | `R_R88_32` | 32-bit | S + A | none | `.4byte sym`, DWARF, far pointers |
| 8 | `R_R88_PAGE16` | word | PAGE(S + A) | fits in 16 bits | `.2byte page(sym)` |
| 9 | `R_R88_PAGE_LO8` | byte | PAGE(S + A) & `$FF` | none | `#lo(page(sym))` |
| 10 | `R_R88_PAGE_HI8` | byte | PAGE(S + A) >> 8 | none | `#hi(page(sym))` |

Words and 32-bit fields are little-endian. Fields need no alignment.

**PC-relative operands.** Every relative instruction is 2 bytes with its offset last, and the offset is relative to the next instruction, which is at P + 1. The assembler therefore writes **A = target offset − 1**: a `jpnz label` relocation has the label's symbol and A = −1. GAS relaxes unresolved or out-of-range unconditional `jmpr` and `jsrr` instructions to absolute `jmp` and `jsr` forms with `R_R88_CALL16`; conditional relative forms such as `jpnz` remain short and are range-checked by ld. A relative branch to a label in another bank is an error in ld (DESIGN.md 7.2).

**`R_R88_CALL16` and `R_R88_16`** compute the same value. They are separate so that ld knows which references are calls: a call from inside the callee's bank needs no stub, but a pointer to a banked function always gets the stub's address.

**PAGE.** `PAGE(x)` is (LMA(x) − `__bank_page_base`) >> `__bank_page_shift`. The two are absolute symbols that the board's linker script defines (MiSTeRocket 0 and 13; the Rocket88 Computer `$8000` and 14). ld's default script (used when no `-T` script is given) defines MiSTeRocket's values. ld looks the two up by name, so they must be plain assignments, not `PROVIDE`.

**Bank errors.** ld refuses a reference into a bank from outside it unless it can send it through a stub: that is, a `R_R88_PCREL8` into or out of a bank, and a `R_R88_8`, `16`, `LO8` or `HI8` against anything in a bank but a function (`STT_FUNC`). gas keeps relocations against functions on the function's symbol, rather than its section's, so that ld can tell.

Numbers 11–127 are reserved for later relocations (relaxation markers, label differences for relaxation, TLS will never be needed). 128–255 are free for experiments in a fork and never appear in a released object.

## Sections
The usual `.text`, `.rodata`, `.data`, `.bss`, `.init_array`, `.fini_array` and DWARF sections, with these additions:

| Section | Use |
|---|---|
| `.text.<fn>` | One per function (`-ffunction-sections` is the compilers' default), so the bank packer can place each one |
| `.text.fixed.<fn>` | A function the bank packer must keep in the main code bank (`__attribute__((fixed))`) |
| `.text.bank<P>.<fn>` | A function the bank packer must put in code bank *P* (`__attribute__((bank(P)))`) |
| `.bank_stubs` | The stubs ld makes for calls into banks (below). The board's script places this input section in the main code bank; ld creates it. |
| `.bank<P>` | Output section for code bank *P* (VMA = the code window, LMA = *P* × page size) |
| `.far.rodata`, `.far.data` | Far data (DESIGN.md 7.3) |
| `.vectors` | ROM platforms: the vectors at `$FFFA` |
| `.r88.callgraph` | Notes for the bank packer and the static frame overlay: each function's frame size and callees. The name is reserved; the format is defined with the compilers, as an addition to v0, and tools ignore the section until then. |

## Bank stubs
A banked function called (`R_R88_CALL16`) from outside its output section, or addressed (`R_R88_16`, `LO8`, `HI8`) from anywhere, gets one stub. `.bank_stubs` is the shared code, then the stubs in the order ld found them:

| Offset | Size | Contents |
|---|---|---|
| 0 | 49 | `__r88_bank_save`: saves the page, maps the stub's page, returns past it |
| 49 | 31 | `__r88_bank_ret`: restores the page, returns to the caller with `RTI` |
| 80 + 15*n* | 15 | Stub *n*: `php` ×4, `jsr __r88_bank_save`, `.2byte` page, `jsr` function, `jmp __r88_bank_ret` |

A banked function therefore finds the stub's 6 bytes, not its caller's stack arguments, above its return address, so a function with stack arguments must not be banked (ABI.md 3). The compilers put such functions in `.text.fixed.<fn>`.

The four `php` reserve stack bytes, which hold the old page and then become an `RTI` frame. That keeps all state on the stack, and returns the function's A, B, C and flags exactly, with DD, EE and R0–R15 untouched. With a 1-byte `__bank_select`, the unused high-byte instructions are `nop`s, so the sizes are the same. The stub's page is PAGE(function), as for `R_R88_PAGE16`.

## Symbols
| Symbol | Meaning |
|---|---|
| `__r0` … `__r15` | The pseudo-registers (DESIGN.md 6.2), absolute, from the board's linker script |
| `__bank_page_base`, `__bank_page_shift` | The PAGE parameters above |
| `__bank_select`, `__bank_select_width` | The register that maps a page into the code window, and its width in bytes, 1 or 2: MiSTeRocket `$FE0A` (`MMU_SLOT5`) and 2, the Rocket88 Computer `$FE48` (`BANK`) and 1. Plain assignments in the board's script; needed only if there are stubs. |
| `__r88_bank_save`, `__r88_bank_ret`, `__bank_stub_<fn>` | Local function symbols ld gives the parts of `.bank_stubs`, for disassembly and debuggers (`<fn>.<n>` if two banked functions share a name) |
| `_start` | The entry point |
| `__stack` | The stack's starting SP, from the board's script |
| `__data_start`, `__data_load`, `__data_size` | ROM-style scripts: `.data`'s RAM address, its load address and its size, for the startup code to copy |
| `__bss_start`, `__bss_size` | `.bss`, for the startup code to clear (`__bss_end` too) |
