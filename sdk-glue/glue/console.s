; libmisterocket: the C library's console output
;
; The C library's stdout and stderr write each character with
; __r88_putc. On MiSTeRocket it goes to the text layer, through the SDK's
; text_putc, which text_init (font, cleared map, layer on) sets up the
; first time, unless the program has turned the layer on itself. It also
; goes to mremu's semihosting port, which the core and mremu without
; --semihost ignore, so tests can read it. This replaces libr88rt's
; __r88_putc, which only writes the semihosting port: give libmisterocket
; to the linker before libr88rt.

	.include "sdk_all.inc"
	.section .text.__r88_putc,"ax",@progbits
	.globl __r88_putc
	.type __r88_putc, @function

SEMI_PUTC = 0xFEF0

; void __r88_putc(char c), c in A
__r88_putc:
	sta SEMI_PUTC
	cpa #13                     ; '\r': nothing on the screen
	jpnz __r88_putc_1
	rts
__r88_putc_1:
	pha
	lda VID_CTRL
	and #(1 << TEXT_LAYER)
	jpnz __r88_putc_2
	jsr text_init
__r88_putc_2:
	pla
	jmp text_putc
	.size __r88_putc, .-__r88_putc
