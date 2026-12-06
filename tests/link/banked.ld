/* A banked MiSTeRocket layout for tests/link/banked.s, as r88-bank will
   generate them: the main code bank in $0000-$9FFF, code banks 8 and 9 in
   the code window (slot 5, $A000-$BFFF), loaded at SDRAM $10000 and
   $12000. */
OUTPUT_FORMAT("elf32-r88")
OUTPUT_ARCH(r88)
ENTRY(_start)

__bank_page_base = 0;
__bank_page_shift = 13;
__bank_select = 0xFE0A;		/* MMU_SLOT5 */
__bank_select_width = 2;

MEMORY
{
  main (rwx) : ORIGIN = 0x0000, LENGTH = 0xA000
  ram (rw)   : ORIGIN = 0xE000, LENGTH = 0x1E00
}

SECTIONS
{
  /* First, so that .text.* below doesn't take their sections */
  .bank8 0xA000 : AT (0x10000) { *(.text.bank8.*) }
  .bank9 0xA000 : AT (0x12000) { *(.text.bank9.*) }

  .text 0x0000 :
  {
    _start = .;
    KEEP (*(.text.entry))
    *(.bank_stubs)
    *(.text .text.*)
  } > main
  .rodata : { *(.rodata .rodata.*) } > main
  .data : { *(.data .data.*) } > main
  .bss (NOLOAD) : { *(.bss .bss.*) *(COMMON) } > ram

  __r0 = 0xFF00;
}
