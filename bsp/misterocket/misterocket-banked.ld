/* MiSTeRocket, banked layout (docs/DESIGN.md 7.1, 7.2): the template
   r88-bank fills in. Don't link with it directly: run r88-bank on the
   program's objects, and link with the script it writes.

   The main code bank is $0000-$9FFF (slots 0-4): the entry code, the bank
   stubs, the code r88-bank keeps there, and all rodata and data. Code
   banks are mapped into the code window, slot 5 ($A000-$BFFF): code bank
   P is SDRAM page P, at P * $2000 in the .R88 file. Slot 6 is the SDK's
   window; .bss and the stack are in slot 7, as in the flat layout. */

OUTPUT_FORMAT("elf32-r88")
OUTPUT_ARCH(r88)
ENTRY(_start)

/* PAGE(): 8 KB pages, page n at SDRAM n * $2000 */
__bank_page_base = 0;
__bank_page_shift = 13;

/* Bank stubs map pages into the code window, slot 5 */
__bank_select = 0xFE0A;		/* MMU_SLOT5 */
__bank_select_width = 2;

MEMORY
{
  main (rwx) : ORIGIN = 0x0000, LENGTH = 0xA000
  ram (rw)   : ORIGIN = 0xE000, LENGTH = 0x1E00
  far (rw)   : ORIGIN = @R88_FAR@, LENGTH = 0x2000000 - @R88_FAR@
}

SECTIONS
{
  /* The code banks r88-bank chose, first, so that the main bank's
     .text.* below doesn't take their sections */
  /* @R88_BANKS@ */

  .text 0x0000 :
  {
    _start = .;
    KEEP (*(.text.entry))	/* the jump at $0000 */
    *(.bank_stubs)
    *(.text .text.*)
  } > main

  .rodata : { *(.rodata .rodata.*) } > main
  .data : { *(.data .data.*) } > main

  .bss (NOLOAD) :
  {
    __bss_start = .;
    *(.bss .bss.*) *(COMMON)
    __bss_end = .;
  } > ram

  /* Far data (DESIGN.md 7.3), at linear addresses from the first page
     after the code banks, which r88-bank puts in for @R88_FAR@ */
  .far.rodata : { *(.far.rodata .far.rodata.*) } > far
  .far.data : { *(.far.data .far.data.*) } > far

  /* The stack starts at $FE00 and grows down into what .bss leaves.  */
  __stack = 0xFE00;

  /* The pseudo-registers __r0-__r15 are the SDK's R0-R15 (DESIGN.md 6.2) */
  __r0 = 0xFF00;   __r1 = 0xFF02;   __r2 = 0xFF04;   __r3 = 0xFF06;
  __r4 = 0xFF08;   __r5 = 0xFF0A;   __r6 = 0xFF0C;   __r7 = 0xFF0E;
  __r8 = 0xFF10;   __r9 = 0xFF12;   __r10 = 0xFF14;  __r11 = 0xFF16;
  __r12 = 0xFF18;  __r13 = 0xFF1A;  __r14 = 0xFF1C;  __r15 = 0xFF1E;

  .comment 0 : { *(.comment) }
  /DISCARD/ : { *(.note.GNU-stack) }
}
