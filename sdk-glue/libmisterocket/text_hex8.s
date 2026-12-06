; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused text_hex8, text_hex16

	.include "sdk_all.inc"
	.section .text.text_hex8,"ax",@progbits
	.globl text_hex16
	.type text_hex16, @function
	.globl text_hex8
	.type text_hex8, @function

text_hex16:
	lda b
	PUSHBC
	jsr text_hex8
	PULLBC
	lda c
text_hex8:
	pha
	lsr a
	lsr a
	lsr a
	lsr a
	jsr _text_hexdigit
	pla
	and #15
_text_hexdigit:
	cpa #10
	jpnc _thd_09
	add #65 - 10 - 48
_thd_09:
	add #48
	jmp text_putc
