; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused text_at

	.include "sdk_all.inc"
	.section .text.text_at,"ax",@progbits
	.globl text_at
	.type text_at, @function

text_at:
	sta text_col
	stc text_row
	rts
