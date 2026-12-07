/* MiSTeRocket, flat layout (docs/DESIGN.md 7.1): what the core's MMU shows
   at reset, with no banks. The program image runs from $0000 (the core
   starts there), and objcopy -O binary turns the ELF file into a .R88 file
   whose offsets are SDRAM addresses.

   v0: the program image is $0000-$DFFF (slots 0-6; slot 6 is the SDK's
   window, so the packer will keep data out of it once it exists), .bss and
   the stack are in $E000-$FDFF, and the SDK owns $FF00-$FFF9. .data is
   loaded with the image, as r88asm programs do: the C startup code (M5)
   will copy it from a pristine image instead. Banked programs get a
   generated script (r88-bank). */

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
  .data : { *(.data .data.*) } > image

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

  .comment 0 : { *(.comment) }
  /DISCARD/ : { *(.note.GNU-stack) }
}
