; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused text_print

	.include "sdk_all.inc"
	.section .text.text_print,"ax",@progbits
	.globl text_print
	.type text_print, @function

text_print:
	lda (bc)
	jmpz _tpr_done
	PUSHBC
	jsr text_putc
	PULLBC
	inc bc
	jmpr text_print
_tpr_done:
	rts
