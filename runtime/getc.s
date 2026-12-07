; __r88_getc: the C library's console input. stdin reads each character
; with it. This one reads mremu's semihosting port (mremu --semihost).
; On hardware the port reads 0 and never ends.

SEMI_GETC = 0xFEF1
SEMI_STATUS = 0xFEF2		; bit 0: standard input has ended

	.section .text.__r88_getc,"ax"
	.globl __r88_getc
	.type __r88_getc,@function
; int __r88_getc(void): the next byte, or -1 at the end, in BC
__r88_getc:
	lda SEMI_GETC
	ldc a
	ldb #0
	lda SEMI_STATUS
	and #1
	jmpz .Lbyte
	ldb #0xFF		; the end: -1
	ldc #0xFF
.Lbyte:
	rts
	.size __r88_getc, .-__r88_getc

	.section .note.GNU-stack,"",@progbits
