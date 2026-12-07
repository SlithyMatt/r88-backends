; __r88_putc: the C library's console output, by default. stdout and stderr
; write each character with it. This one writes to mremu's semihosting
; port (mremu --semihost), which hardware ignores; a board library
; (libmisterocket) gives its own, ahead of this one.

SEMI_PUTC = 0xFEF0

	.section .text.__r88_putc,"ax"
	.globl __r88_putc
	.type __r88_putc,@function
; void __r88_putc(char c), c in A
__r88_putc:
	sta SEMI_PUTC
	rts
	.size __r88_putc, .-__r88_putc

	.section .note.GNU-stack,"",@progbits
