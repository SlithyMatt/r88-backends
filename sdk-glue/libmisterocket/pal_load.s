; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused pal_load

	.include "sdk_all.inc"
	.section .text.pal_load,"ax",@progbits
	.globl pal_load
	.type pal_load, @function

pal_load:
	sta R7                      ; the index
	exd
	STBC_M R6                   ; the count
	exd
	exd                         ; DD -> the colors
	WINDOW_OPEN PAGE_VDP_TABLES
_pl_loop:
	lda R7
	jsr _pal_ptr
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
	inc dd
	lda R7
	inc a
	sta R7
	lda R6                      ; count - 1
	sub #1
	sta R6
	lda R6+1
	sbc #0
	sta R6+1
	ora R6
	jpnz _pl_loop
	WINDOW_CLOSE
	rts
