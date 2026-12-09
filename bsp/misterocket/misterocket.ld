/* MiSTeRocket, flat layout (docs/DESIGN.md 7.1): what the core's MMU shows
   at reset, with no banks. The program image runs from $0000 (the core
   starts there), and objcopy -O binary turns the ELF file into a .R88 file
   whose offsets are SDRAM addresses.

   v0: the program image is $0000-$DFFF (slots 0-6; slot 6 is the SDK's
   window, so the packer will keep data out of it once it exists), .bss and
   the stack are in $E000-$FDFF, and the SDK owns $FF00-$FFF9. .data's initial
   values are loaded beyond the first 64 KB, and crt0 copies them. Banked
   programs get a generated script (r88-bank). */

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
  image (rwx) : ORIGIN = 0x0000, LENGTH = 0xE000
  ram (rw)    : ORIGIN = 0xE000, LENGTH = 0x1E00
  far (rw)    : ORIGIN = 0x10000, LENGTH = 0x2000000 - 0x10000
}

SECTIONS
{
  .text 0x0000 :
  {
    _start = .;
    KEEP (*(.text.entry))	/* the jump at $0000 */
    *(.bank_stubs)		/* empty without banks */
    *(.text .text.*)
  } > image

  .rodata : { *(.rodata .rodata.*) } > image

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
  } > image

  /* .data runs here, but is loaded beyond the first 64 KB, where the CPU
     can't see it (DESIGN.md 11.3): crt0 copies it by DMA, so every start,
     the OSD Reset's too, gets its initial values */
  .data :
  {
    __data_start = .;
    *(.data .data.*)
    __data_end = .;
  } > image AT > far
  __data_load = LOADADDR (.data);
  __data_size = SIZEOF (.data);
  __data_dma = 1;
  __data_load_page = __data_load >> 13;
  __data_start_page = __data_start >> 13;

  /* The heap (malloc): the rest of the image's RAM, up to slot 6, the SDK's window */
  __heap_start = __data_end;
  __heap_end = 0xC000;

  /* @R88_FRAMES@ */

  .bss (NOLOAD) :
  {
    __bss_start = .;
    *(.bss .bss.*) *(COMMON)
    __bss_end = .;
  } > ram

  /* Far data (DESIGN.md 7.3): VMA = LMA = its linear address, from page 8
     ($10000), just past what the CPU sees at reset. The CPU reaches it
     only through the __far_* helpers, which map its page. */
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
