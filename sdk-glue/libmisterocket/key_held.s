; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused key_held

	.include "sdk_all.inc"
	.section .text.key_held,"ax",@progbits
	.globl key_held
	.type key_held, @function

key_held:
	stc R7                      ; extended
	pha
	and #7
	jsr _bitmask
	sta R6
	pla
	lsr a
	lsr a
	lsr a
	ldb a
	lda R7
	jmpz _kh_index
	lda b
	add #32
	ldb a
_kh_index:
	lda b
	add #_kbd_held & 0xFF
	ldc a
	lda #_kbd_held >> 8
	adcz
	ldb a
	lda (bc)
	and R6
	jmpz _kh_no
	lda #1
	rts
_kh_no:
	lda #0
	rts
