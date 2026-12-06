; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused spr_set

	.include "sdk_all.inc"
	.section .text.spr_set,"ax",@progbits
	.globl spr_set
	.type spr_set, @function

spr_set:
	jsr _spr_ptr
	WINDOW_OPEN PAGE_SPRITES
	jsr _spr_xy
	lda R0
	sta (bc)
	inc bc
	lda R0+1
	sta (bc)
	inc bc
	lda R1
	sta (bc)
	inc bc
	lda R2
	sta (bc)
	WINDOW_CLOSE
	rts
