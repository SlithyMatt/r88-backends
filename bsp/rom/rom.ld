/* Generic ROM system (docs/DESIGN.md 2.3): code and constants in ROM, the
   vectors at $FFFA, variables and the stack in RAM. For custom boards and
   the Verilog testbench; copy it and change MEMORY for another board.

   Execution starts at the reset vector, so the program (later, crt0)
   supplies .vectors (.2byte irq, nmi, reset) and its reset code sets SP
   from __stack, copies __data_size bytes of .data from __data_load to
   __data_start and zeroes __bss_size bytes from __bss_start. Make the
   image with r88-elf-objcopy -O binary (__rom_start to $FFFF), or with
   -O verilog --verilog-data-width=1 for $readmemh. */

OUTPUT_FORMAT("elf32-r88")
OUTPUT_ARCH(r88)
ENTRY(_start)

MEMORY
{
  ram (rwx) : ORIGIN = 0x0000, LENGTH = 0x8000
  rom (rx)  : ORIGIN = 0x8000, LENGTH = 0x7FFA
  vectors (r) : ORIGIN = 0xFFFA, LENGTH = 6
}

SECTIONS
{
  .text :
  {
    __rom_start = .;
    KEEP (*(.text.entry))
    *(.text .text.*)
  } > rom

  .rodata : { *(.rodata .rodata.*) } > rom

  /* In RAM, loaded into ROM after .rodata: the reset code copies it */
  .data :
  {
    __data_start = .;
    *(.data .data.*)
    __data_end = .;
  } > ram AT > rom
  __data_load = LOADADDR (.data);
  __data_size = SIZEOF (.data);

  .bss (NOLOAD) :
  {
    __bss_start = .;
    *(.bss .bss.*) *(COMMON)
    __bss_end = .;
  } > ram
  __bss_size = SIZEOF (.bss);

  .vectors : { KEEP (*(.vectors)) } > vectors

  /* The pseudo-registers __r0-__r15 (DESIGN.md 6.2) are the top 32 bytes
     of RAM. The stack starts below them and grows down into what .data
     and .bss leave. */
  __r0 = ORIGIN (ram) + LENGTH (ram) - 32;   __r1 = __r0 + 2;    __r2 = __r0 + 4;    __r3 = __r0 + 6;
  __r4 = __r0 + 8;       __r5 = __r0 + 10;   __r6 = __r0 + 12;   __r7 = __r0 + 14;
  __r8 = __r0 + 16;      __r9 = __r0 + 18;   __r10 = __r0 + 20;  __r11 = __r0 + 22;
  __r12 = __r0 + 24;     __r13 = __r0 + 26;  __r14 = __r0 + 28;  __r15 = __r0 + 30;
  __stack = __r0;

  .comment 0 : { *(.comment) }
  /DISCARD/ : { *(.note.GNU-stack) }
}
