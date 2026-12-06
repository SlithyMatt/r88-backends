; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused spr_hide

	.include "sdk_all.inc"
	.section .text.spr_hide,"ax",@progbits
	.globl spr_hide
	.type spr_hide, @function

spr_hide:
	jsr _spr_ptr
	lda c
	ora #SPR_PAL
	ldc a
	WINDOW_OPEN PAGE_SPRITES
	lda (bc)
	and #(~SPR_ON & 0xFFFF) & 0xFF
	sta (bc)
	WINDOW_CLOSE
	rts
