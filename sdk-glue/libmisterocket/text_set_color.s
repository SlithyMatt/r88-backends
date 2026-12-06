; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused text_set_color

	.include "sdk_all.inc"
	.section .text.text_set_color,"ax",@progbits
	.globl text_set_color
	.type text_set_color, @function

text_set_color:
	and #15
	sta text_color
	rts
