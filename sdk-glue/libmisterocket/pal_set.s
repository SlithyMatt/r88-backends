; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused pal_set

	.include "sdk_all.inc"
	.section .text.pal_set,"ax",@progbits
	.globl pal_set
	.type pal_set, @function

pal_set:
	exd                         ; DD -> the color
	jsr _pal_ptr
	WINDOW_OPEN PAGE_VDP_TABLES
	lda (dd)
	sta (bc)
	inc bc
	inc dd
	lda (dd)
	sta (bc)
	inc bc
	inc dd
	lda (dd)
	sta (bc)
	WINDOW_CLOSE
	rts
