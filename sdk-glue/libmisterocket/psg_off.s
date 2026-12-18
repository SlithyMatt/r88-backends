; Generated from the MiSTeRocket SDK (misterocket cc2128a, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused psg_off

	.include "sdk_all.inc"
	.section .text.psg_off,"ax",@progbits
	.globl psg_off
	.type psg_off, @function

psg_off:
	sta PSG_SEL
	lda #0
	sta PSG_VOL
	rts
