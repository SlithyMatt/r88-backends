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

  /* Constructors and destructors, together, for crt0 and exit */
  .init_array :
  {
    __preinit_array_start = .;
    KEEP (*(.preinit_array))
    __preinit_array_end = .;
    __init_array_start = .;
    KEEP (*(SORT_BY_INIT_PRIORITY (.init_array.*)))
    KEEP (*(.init_array))
    __init_array_end = .;
    __fini_array_start = .;
    KEEP (*(SORT_BY_INIT_PRIORITY (.fini_array.*)))
    KEEP (*(.fini_array))
    KEEP (*(.fini_array*))	/* picolibc's atexit handlers: last, so first */
    __fini_array_end = .;
  } > main

  /* .data runs here, but is loaded beyond the first 64 KB, where the CPU
     can't see it (DESIGN.md 11.3): crt0 copies it by DMA, so every start,
     the OSD Reset's too, gets its initial values */
  .data :
  {
    __data_start = .;
    *(.data .data.*)
    __data_end = .;
  } > main AT > far
  __data_load = LOADADDR (.data);
  __data_size = SIZEOF (.data);
  __data_dma = 1;
  __data_load_page = __data_load >> 13;
  __data_start_page = __data_start >> 13;

  /* The heap (malloc): the rest of the image's RAM, up to the code window */
  __heap_start = __data_end;
  __heap_end = 0xA000;

  /* @R88_FRAMES@ */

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

  /* What crt0 calls before the constructors to set up the board: nothing,
     unless a library (libmisterocket) defines it */
  PROVIDE (__r88_board_init = __r88_board_none);

  .comment 0 : { *(.comment) }
  /DISCARD/ : { *(.note.GNU-stack) *(.r88.callgraph) }
}
