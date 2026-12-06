; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused fm_kc

	.include "sdk_all.inc"
	.section .text.fm_kc,"ax",@progbits
	.globl fm_kc
	.type fm_kc, @function

; Octaves run from C# to C: notes 0-11 are codes 0, 1, 2, 4, 5, 6, 8, 9, 10,
; 12, 13, 14
fm_kc:
	sub #13
	jpnc _fk_ok
	lda #0                      ; below the lowest
	rts
_fk_ok:
	ldc #12
	jsr div8                    ; A = octave, C = note
	cpa #8
	jpnc _fk_in
	lda #0x7E                    ; above the highest
	rts
_fk_in:
	asl a
	asl a
	asl a
	asl a
	sta R6
	lda c
	add #_fm_notes & 0xFF
	ldc a
	lda #_fm_notes >> 8
	adcz
	ldb a
	lda (bc)
	ora R6
	rts
_fm_notes:
	.byte 0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14
