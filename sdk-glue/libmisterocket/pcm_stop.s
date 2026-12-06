; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused pcm_stop

	.include "sdk_all.inc"
	.section .text.pcm_stop,"ax",@progbits
	.globl pcm_stop
	.type pcm_stop, @function

pcm_stop:
	sta PCM_SEL
	lda #0
	sta PCM_CTRL
	rts
