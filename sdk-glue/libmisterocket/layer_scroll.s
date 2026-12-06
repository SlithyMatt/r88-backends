; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused layer_scroll

	.include "sdk_all.inc"
	.section .text.layer_scroll,"ax",@progbits
	.globl layer_scroll
	.type layer_scroll, @function

layer_scroll:
	PUSHDD
	jsr _layer_regs             ; DD -> CTRL; HSCROLL is at +8
	exd
	lda c
	add #8
	ldc a
	exd
	lda c
	sta (dd)
	inc dd
	lda b
	sta (dd)
	inc dd
	PULLBC                      ; the vertical scroll
	lda c
	sta (dd)
	inc dd
	lda b
	sta (dd)
	rts
