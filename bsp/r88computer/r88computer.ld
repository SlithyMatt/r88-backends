/* Rocket88 Computer (rocket88 verilog/system; docs/DESIGN.md 2.2): a
   program in the boot RAM, $F000-$FFFF, which the FPGA loads from
   boot.mem when it is configured. Nothing loads programs into SDRAM yet,
   so this is the board's only layout.

   Code, constants and .data's initial values are in $F000-$FDFF; .data,
   .bss and the stack are in SDRAM at $0000-$7FFF, which leaves the bank
   window ($8000-$BFFF) and the video memory to the program. The
   pseudo-registers are at $FF00-$FF1F, as on MiSTeRocket, and
   $FF20-$FFF9 takes code in sections named .text.boot_hi.*.

   Execution starts at the reset vector, so the program (later, crt0)
   supplies .vectors (.2byte irq, nmi, reset) and its reset code sets SP
   from __stack, copies __data_size bytes of .data from __data_load to
   __data_start and zeroes __bss_size bytes from __bss_start. RAM keeps
   its contents through RESET, so the copy also gives each reset a clean
   start.

   Make boot.mem with
     r88-elf-objcopy -O binary prog.elf prog.bin    (4096 bytes, $F000-$FFFF)
     xxd -p -c1 prog.bin > boot.mem
   and build the FPGA as rocket88's verilog/system/README.md says. */

OUTPUT_FORMAT("elf32-r88")
OUTPUT_ARCH(r88)
ENTRY(_start)

/* No code banks: the boot RAM can't hold enough code to need them. */
__bank_page_base = 0x8000;
__bank_page_shift = 14;

MEMORY
{
  ram (rwx)    : ORIGIN = 0x0000, LENGTH = 0x8000
  boot (rx)    : ORIGIN = 0xF000, LENGTH = 0x0E00
  boot_hi (rx) : ORIGIN = 0xFF20, LENGTH = 0x00DA
  vectors (r)  : ORIGIN = 0xFFFA, LENGTH = 6
}

SECTIONS
{
  /* First, so that .text.* below doesn't take its sections */
  .boot_hi : { *(.text.boot_hi .text.boot_hi.*) } > boot_hi

  .text :
  {
    KEEP (*(.text.entry))
    *(.text .text.*)
  } > boot

  .rodata : { *(.rodata .rodata.*) } > boot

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
  } > boot

  /* In RAM, loaded into the boot RAM after .rodata: the reset code copies
     it */
  .data :
  {
    __data_start = .;
    *(.data .data.*)
    __data_end = .;
  } > ram AT > boot
  __data_load = LOADADDR (.data);
  __data_size = SIZEOF (.data);

  .bss (NOLOAD) :
  {
    __bss_start = .;
    *(.bss .bss.*) *(COMMON)
    __bss_end = .;
  } > ram
  __bss_size = SIZEOF (.bss);

  /* The heap (malloc): from .bss to the stack, less __stack_size bytes
     for it (1 KB unless the program defines it) */
  __heap_start = __bss_end;
  __heap_end = __stack - (DEFINED (__stack_size) ? __stack_size : 0x400);

  .vectors : { KEEP (*(.vectors)) } > vectors

  /* The stack starts at the top of RAM and grows down into what .data and
     .bss leave. */
  __stack = 0x8000;

  /* The pseudo-registers __r0-__r15 (DESIGN.md 6.2) */
  __r0 = 0xFF00;   __r1 = 0xFF02;   __r2 = 0xFF04;   __r3 = 0xFF06;
  __r4 = 0xFF08;   __r5 = 0xFF0A;   __r6 = 0xFF0C;   __r7 = 0xFF0E;
  __r8 = 0xFF10;   __r9 = 0xFF12;   __r10 = 0xFF14;  __r11 = 0xFF16;
  __r12 = 0xFF18;  __r13 = 0xFF1A;  __r14 = 0xFF1C;  __r15 = 0xFF1E;

  /* What crt0 calls before the constructors to set up the board: nothing,
     unless a library (libmisterocket) defines it */
  PROVIDE (__r88_board_init = __r88_board_none);

  .comment 0 : { *(.comment) }
  /DISCARD/ : { *(.note.GNU-stack) }
}
