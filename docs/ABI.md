# Rocket88 C ABI

**Version 0, frozen 2026-12-06.** GCC, Clang, the runtime library, the C library and hand-written assembly that C calls must all follow it exactly, so that their objects link together. [ELF.md](ELF.md) defines the object format, and [DESIGN.md](DESIGN.md) section 6 gives the reasons for these choices.

**Changes.** v0 can gain things that old objects don't use: new types (such as `_BitInt`), attributes, sections and symbols. Anything that changes how an existing program's objects work together makes a new version, which is recorded in `e_flags` (ELF.md), and ld refuses to mix versions.

## 1. Data
| C type | Size (bytes) | Notes |
|---|---|---|
| `char`, `unsigned char` | 1 | Plain `char` is **unsigned** (`__CHAR_UNSIGNED__` is defined) |
| `signed char` | 1 | |
| `_Bool` / `bool` | 1 | 0 or 1 |
| `short`, `int` | 2 | |
| `long` | 4 | |
| `long long` | 8 | |
| `enum` | 2 | Always the size of `int`; constants must fit in `int` or `unsigned int` |
| Data and function pointers | 2 | |
| `__far` pointers | 4 | A linear address: page × `$2000` + offset (DESIGN.md 7.3) |
| `float` | 4 | IEEE 754 binary32 |
| `double`, `long double` | 8 | IEEE 754 binary64 |
| `size_t` | 2 | `unsigned int` |
| `ptrdiff_t`, `intptr_t` | 2 | `int` |
| `wchar_t` | 2 | `int`, as AVR has it; `wint_t` is `int` too. Wide characters are not meant for Unicode here. |
| `sig_atomic_t` | 1 | `unsigned char`: only byte accesses are atomic |

- **Little-endian**: the least significant byte is at the lowest address, for integers, pointers and floating-point values.
- **Every alignment is 1**: every type, `max_align_t`, the stack, and every object. The bus is 8 bits wide, so padding gains nothing.
- **Structs** lay out their members in order with no padding; a struct's size is the sum of its members' sizes. A union's size is its largest member's.
- **Bit-fields** are allocated in declaration order, starting at bit 0 (the least significant) of the lowest byte, with no regard to their declared type, and a field may straddle bytes. A zero-width bit-field moves the next one to the start of a byte. A plain `int` bit-field is signed.
- **The null pointer** is address 0. On MiSTeRocket, `$0000` holds the entry jump, so no object or function a program can point to is there.
- A pointer to a banked function is its **bank stub**'s address (DESIGN.md 7.2), so every function pointer is 16 bits and works from any bank.

## 2. Registers
| Register | Size | Role |
|---|---|---|
| A | 8 | Argument and result, caller-saved |
| BC (B high, C low) | 16 | Argument and result, caller-saved |
| DD, EE | 16 | Arguments and results, caller-saved |
| P | 8 | Flags, caller-saved. **D (decimal mode) is clear** at every call and return. Functions leave I (interrupt disable) as they found it, unless that is their job. |
| SP | 16 | Callee-saved |
| `__r0` … `__r7` | 16 each | **Pseudo-registers**: arguments and results, caller-saved |
| `__r8` … `__r15` | 16 each | **Pseudo-registers**: callee-saved |

The **pseudo-registers** are 32 bytes of memory that both compilers allocate like registers: sixteen 16-bit variables, low byte first, named by the absolute symbols `__r0` … `__r15`, with `__rN = __r0 + 2N`. The board's linker script places them: `$FF00` on MiSTeRocket and the Rocket88 Computer, where they are the MiSTeRocket SDK's R0–R15.

## 3. Calls
A call is `JSR` (or a conditional or relative form), and a return is `RTS`. Calls into code banks go through stubs that ld makes, which preserve everything (ELF.md), so the convention below is the same for banked functions. A stub does put its own state on the stack between a caller's stack arguments and the return address, so **a function with stack arguments**, which every variadic function has, **is never in a code bank**: both compilers put it in `.text.fixed.<name>`, as if it were `__attribute__((fixed))`, and `bank(P)` on one is an error. Assembly functions with stack arguments need the same section.

### 3.1 Arguments
The **places**, in order, are **A**, which takes only 8-bit arguments, then **BC, DD, EE, `__r0`, `__r1`, … `__r7`**, which take 16 bits each.

Each argument, from left to right, is given places by its class:

| Class | Types | Places |
|---|---|---|
| 8-bit | `char` types, `_Bool`, structs and unions of 1 byte | A if it is free; else the next free 16-bit place, in its low byte (C for BC) |
| 16-bit | `short`, `int`, `enum`, pointers, structs and unions of 2 bytes | The next free 16-bit place |
| 32-bit | `long`, `float`, `__far` pointers | The next two free 16-bit places, low word first |
| 64-bit | `long long`, `double`, `long double` | The next four free 16-bit places, lowest word first |
| 128-bit | Vectors of integers of 16 bytes, `_Complex double`, `_Complex long long` | The next eight free 16-bit places, lowest word first |
| By reference | Structs and unions of 3 bytes or more | The caller makes a copy, which the callee may change, and passes a pointer to it as a 16-bit argument |

**Complex values** are passed as integers of their size, in the class above for that size, the real part in the low bytes and the imaginary part above it: `_Complex char` is 16-bit, `_Complex int` 32-bit, `_Complex float` and `_Complex long` 64-bit. **Vectors** (GCC's `vector_size`) of integer elements that are 1, 2, 4, 8 or 16 bytes are passed as integers of their size, in the class above for that size. Any other vector, of `float` or `double` elements or bigger than 16 bytes, is passed as a struct of its size, by reference.

- The 16-bit places are used in order, so the places an argument gets are always consecutive. A stays free for a later 8-bit argument when earlier arguments are wider: `f(int x, char c)` passes x in BC and c in A.
- When an argument doesn't fit in the places that are left, it **and every argument after it** go on the stack.
- In a 16-bit place, the high byte of an 8-bit argument is undefined.
- Arguments are not promoted when there is a prototype. A call without one passes promoted arguments, as C says.
- **Variadic functions**: the named arguments follow the rules above. The variadic ones all go on the stack, after any named arguments that went there, with C's default promotions (`char` and `short` become `int`, `float` becomes `double`).

Examples, from the SDK: `f(uint8_t n, void *p)` passes n in A and p in BC; `f(void *p, void *q, uint8_t n)` passes p in BC, q in DD and n in A; `f(uint8_t a, uint8_t b)` passes a in A and b in C. And `f(long x, int y)` passes x in BC (low) and DD (high), and y in EE.

### 3.2 The stack
- The stack grows down, and **SP points at the last byte pushed**: a push writes at SP − 1 and leaves SP there.
- **Stack arguments** are pushed by the caller from right to left, so in memory they are in order, from the lowest address up, each taking its size in bytes (little-endian, no padding). After the `JSR`, the return address is at SP (low byte) and SP + 1 (high byte), and the first stack argument starts at **SP + 2**.
- **The caller removes them** after the call.
- Memory below SP is not safe to use: an interrupt can push there at any time.
- `va_list` is a `char *` pointing at the next variadic argument on the stack.

### 3.3 Results
| Result | Where |
|---|---|
| 8-bit (as the classes above, `_Bool` as 0 or 1) | A |
| 16-bit | BC |
| 32-bit (including `float`) | BC (bits 15–0) and DD (bits 31–16) |
| 64-bit (including `double`) | BC, DD, EE and `__r0`, from the lowest 16 bits to the highest |
| Structs and unions of 1–4 bytes | As an integer of the next size up (1, 2 or 4 bytes), with the struct's bytes in its low bytes; the rest is undefined |
| Larger structs and unions | In memory the caller provides: the caller passes its address as a hidden first argument (so it is in BC), and the function returns that address in BC |
| Complex values, vectors | Complex values, and vectors of integers, of 1–8 bytes as integers of their size; those of 16 bytes in memory, as larger structs are. Other vectors as structs of their size |

Nothing is returned in the flags. Where an SDK routine reports in the carry flag, libmisterocket has a C wrapper that returns it as a `bool` (DESIGN.md 6.3).

### 3.4 Frames
How a function keeps its locals is its own business: on the stack (a dynamic frame), or at addresses assigned at link time (a static frame, for functions that can't be recursive or reentrant). Neither shows at the call. There is no frame pointer register; a function that needs one keeps it in a callee-saved pseudo-register.

Since there is no frame chain, `__builtin_frame_address (0)` is the CFA, the value SP had before the `JSR` (section 6), and `__builtin_return_address (0)` is the word at CFA − 2. With a nonzero argument both give 0, in both compilers. GCC also warns there.

Static frames that overlap need the whole program's call graph, which objects will record in `.r88.callgraph` (ELF.md). That section's format is defined with the compilers, as an addition to v0, and an object without it must work alone: its functions use dynamic frames, or static frames that overlap no other object's.

### 3.5 Inline assembly
Both compilers take the same register constraints: `r` is a pseudo-register, `a` is A, and `x` is BC, DD or EE (C for a byte). They move a value into A, BC, DD or EE just before the asm and out just after, as they do for a call. They write an operand the same way:

- **BC, DD, EE**, A, B and C are written by name: `bc`, `a`, `c`.
- A **register** operand (`r`) is where it is in the pseudo-registers, `__rN` (or `__rN+1` for a byte in a high half), which instructions take as an absolute operand.
- A **memory** operand (`m`, or `g` that ended up in memory) at a **fixed address**, such as a global or a constant address, is that address: `gs+2`, `49152`. Instructions take it as an absolute operand: `lda %0`.
- **Any other memory operand** (through a pointer, or on the stack) is **`(bc)`**: the compiler puts its address in BC just before the asm, so `lda %0` and `sta %0` read and write it. An asm like this clobbers BC, so it may step through more bytes with `inc bc`. It can have only one such operand, or several with the same address (as `"+m"` has). A different one is an error.

Which form an operand takes can depend on optimization: once a pointer argument is inlined, it can turn into a global's address. Asm that works with either form uses only instructions that take both absolute and `(bc)` operands, one byte per operand. Asm that steps through bytes with `inc bc` needs the `(bc)` form, so its operand must never be at a fixed address.

## 4. Interrupts
- The CPU saves PC, P, A, B and C when it takes an IRQ or NMI, and `RTI` restores them.
- **Handlers called by the SDK's dispatchers** (`irq_set`, `nmi_start`) are ordinary functions: the dispatcher saves DD, EE and `__r0`–`__r7`, and returns with `RTI`. (libmisterocket assembled with `SDK_IRQ_SAVE=0` doesn't save `__r0`–`__r7`, and can't call C handlers.) Such a handler can be anywhere, banked code included.
- **A raw handler** (`__attribute__((interrupt))`), which a vector points at, saves DD, EE and every pseudo-register it changes, and if it calls a function, all of `__r0`–`__r7` too. It clears D and returns with `RTI`. It must be in the main code bank, and so must code it reaches before it has saved what it must.
- A handler can run while any page is mapped. One that maps a window itself restores the window's page before it returns. Bank stubs already do this.

## 5. Names
- C names are ELF symbol names unchanged, with no leading underscore.
- Names that start with `__r88_` and `__bank_`, and the names `__r0`–`__r15`, are the toolchain's.
- Section names that place code: `.text.<fn>` (one per function), `.text.fixed.<fn>` (keep in the main code bank) and `.text.bank<P>.<fn>` (code bank *P*); ELF.md has the rest.
- Predefined macros: `__R88__`, `__rocket88__`, and one for the board chosen by `-mboard=`, such as `__MISTEROCKET__`.

## 6. Debugging information
DWARF register numbers:

| Number | Register |
|---|---|
| 0, 1, 2 | A, B, C |
| 3, 4 | DD, EE |
| 5 | SP |
| 6 | P |
| 7 | PC, the return address column |
| 16–31 | `__r0`–`__r15` |

A 16-bit value in BC is described as two pieces, C then B. DD, EE and `__rN` are 16-bit registers: a byte in the high half of one is `DW_OP_bit_piece 8, 8` of it. The CFA is the value SP had before the `JSR`, so the return address is at CFA − 2. DWARF code addresses use LMAs, giving banked code unique addresses; data addresses and ELF symbol values remain VMAs, as defined in [ELF.md](ELF.md).

DWARF addresses are 32 bits even though the CPU's PC is 16 bits. This leaves room for unique load addresses when code is placed in multiple banks. GCC and Clang call-frame information use DWARF register 5 for SP and register 7 as the return-address column, with the CFA at entry SP + 2 and the return address at CFA − 2. It is right at every instruction: where code pushes, pulls or moves SP, there is a row. It says where a dynamic frame keeps `__r8`–`__r15`, but not a static frame, whose slots aren't anywhere from the CFA. A function that calls `alloca` has its CFA from its frame pointer, `__r15`, from the prologue's end to the epilogue. At the `RTS` that calls through a pointer, the row is the one for after the call returns, where SP is 4 higher, since a debugger looks it up for that return address.
