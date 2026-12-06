; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused psg_freq

	.include "sdk_all.inc"
	.section .text.psg_freq,"ax",@progbits
	.globl psg_freq
	.type psg_freq, @function

psg_freq:
	sta PSG_SEL
	stc PSG_FREQ
	stb PSG_FREQ+1
	rts
