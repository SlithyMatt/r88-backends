; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused psg_set

	.include "sdk_all.inc"
	.section .text.psg_set,"ax",@progbits
	.globl psg_set
	.type psg_set, @function

psg_set:
	sta PSG_SEL
	stc PSG_FREQ
	stb PSG_FREQ+1
	exe
	stc PSG_WAVE
	exe
	lda R0
	sta PSG_WIDTH
	exd
	stc PSG_VOL
	exd
	rts
