; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused pcm_play

	.include "sdk_all.inc"
	.section .text.pcm_play,"ax",@progbits
	.globl pcm_play
	.type pcm_play, @function

pcm_play:
	sta PCM_SEL
	LDDD PCM_START
	lda #13
	sta R6
_pp_loop:
	lda (bc)
	sta (dd)
	inc bc
	inc dd
	lda R6
	dec a
	sta R6
	jpnz _pp_loop
	lda (bc)
	ora #PCM_PLAY
	sta PCM_CTRL
	rts
