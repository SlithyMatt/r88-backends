# sdk-glue: the MiSTeRocket SDK for the GNU toolchain and C

The [MiSTeRocket](https://github.com/SlithyMatt/misterocket) SDK is written for r88asm. This directory turns it into **libmisterocket**, the same library in GNU assembler syntax for `r88-elf-as` and `r88-elf-ld`, with headers so C programs can call it. The misterocket repository stays the source of truth: nothing here is edited by hand except the tools, wrappers, `sdk.h`, `far_iter.h` and tests.

| Path | |
|---|---|
| [libmisterocket/](libmisterocket) | The SDK in GNU as syntax, **generated** by `tools/convert_sdk.py` |
| [include/misterocket/io.h](include/misterocket/io.h) | Hardware registers (from `misterocket.inc`), **generated** |
| [include/misterocket/sdk_defs.h](include/misterocket/sdk_defs.h) | The SDK's constants, settings and workspace variables, **generated** |
| [include/misterocket/sdk.h](include/misterocket/sdk.h) | C prototypes for the SDK's routines |
| [include/misterocket/far_iter.h](include/misterocket/far_iter.h) | Sequential byte access to `__far` data |
| [API.md](API.md) | The API reference for C programmers; releases have it as a PDF (`scripts/make-pdf.py`) |
| [wrappers/](wrappers) | C wrappers for routines that report in the carry flag, and `div8_qr` |
| [tools/](tools) | The converter, the checker that turns it back, and the tests |
| [tests/](tests) | Test programs |

## Updating after the SDK changes
With the misterocket repository beside this one:
```
python3 sdk-glue/tools/convert_sdk.py              # rewrite the generated files
python3 sdk-glue/tools/test_conversion.py          # check them
```
`convert_sdk.py --check` writes nothing and fails if the generated files are out of date, for CI. `--sdk DIR` points at another copy of the SDK. The generated files name the last misterocket commit that changed the SDK, so commits elsewhere in misterocket don't make them out of date.

## How the SDK maps to the library
- Each `.ifused` block becomes one file (`text_putc.s`, `mul8.s`, …) with its own section. Once `r88-elf-as` exists, each will be one object in `libmisterocket.a`. The linker then takes a routine only when something uses one of its names, as `.ifused` does, and a program's own definition of a name keeps the library's out.
- Names used from another file are `.globl`. Labels used only inside their own routine stay local.
- `sdk.inc` and each source's settings, constants and macros become `.inc` files, all included through `sdk_all.inc`.
- The workspace (`$FF00-$FFF9`) becomes absolute symbols, and `workspace.s` makes the ones C uses global.
- `entry.s` is the jump to `_sdk_start` that `sdk.inc` puts at `$0000`. The linker script places its `.text.entry` section first.
- `manifest.json` records which file came from which block, in order.

The syntax changes are listed at the top of [tools/convert_sdk.py](tools/convert_sdk.py). The instructions themselves don't change.

**Settings.** `TEXT_LAYER`, `SDK_WINDOW_SLOT` and the rest are set when the library is assembled, not by the program. The default library uses the SDK's defaults. A program that needs others assembles its own copy with `--defsym TEXT_LAYER=0` (and so on), and gives C the same values with `-DTEXT_LAYER=0`, so `sdk_defs.h` agrees.

## C
```c
#include <misterocket/sdk.h>

void main(void)
{
    text_init();
    text_print("Hello from C");
    for (;;) {
        wait_frame();
        input_update();
        if (joy_pressed[0] & JOY_A)
            text_putc('!');
    }
}
```
The SDK's calling convention is the C ABI, so most routines are called directly. Each prototype in `sdk.h` notes the registers its arguments go in.
- **Carry results:** `disk_read`, `disk_write`, `disk_wait` and `save_check` report in the carry flag, which C can't see. Call them as `disk_read_ok` and so on, which return `true` for success.
- **div8:** its two results come back as a `div8_t` from `div8_qr`.
- **Random numbers:** the SDK's generator is `sdk_rand` (with `rand_below`), named so that it doesn't clash with the C library's `rand`.
- **Interrupt handlers:** ones installed with `irq_set` or `nmi_start` are plain C functions.

## Checking the conversion
There is no r88 GNU assembler yet, so [tools/test_conversion.py](tools/test_conversion.py) checks the conversion another way:
1. The generated files are up to date with the SDK.
2. 5,000 random r88asm expressions keep their values when converted and read back with GNU as's precedence and semantics.
3. [tools/gas2r88.py](tools/gas2r88.py) reads the generated files the way GNU as would and writes them back as an r88asm SDK. The modeled rules are its operator precedence, `~` inverting every bit, comparisons giving −1, macro arguments split at spaces as well as commas, `.fill`'s repeat/size/value and `.ascii`'s escapes. **Every program that uses the SDK** (six demos, Klondike, the SDK's test program and its template) must assemble to exactly the same bytes with it as with the original SDK.
4. The wrappers, turned back the same way, run on mremu ([tests/wrappers_test.asm](tests/wrappers_test.asm)), and the results they leave in Save RAM are checked.

The test needs Python 3 and the misterocket repository beside this one, with its r88asm and mremu, which it builds if needed.

With the real GNU assembler, [tests/link/test_link.py](../tests/link/test_link.py) assembles every file here with `r88-elf-as`, builds `libmisterocket.a`, and links a program against it that runs on mremu.
