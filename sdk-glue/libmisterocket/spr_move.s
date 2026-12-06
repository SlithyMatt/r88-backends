; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused spr_move

	.include "sdk_all.inc"
	.section .text.spr_move,"ax",@progbits
	.globl spr_move
	.type spr_move, @function

spr_move:
	jsr _spr_ptr
	WINDOW_OPEN PAGE_SPRITES
	jsr _spr_xy
	WINDOW_CLOSE
	rts
