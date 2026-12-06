; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused mul8

	.include "sdk_all.inc"
	.section .text.mul8,"ax",@progbits
	.globl mul8
	.type mul8, @function
; MiSTeRocket SDK: arithmetic and random numbers
;
;   mul8        A * C -> BC                         (unsigned)
;   mul16       BC * DD -> BC (bits 15-0), DD (bits 31-16)
;   div8        A / C -> A quotient, C remainder; carry set if C = 0
;   div16       BC / DD -> BC quotient, DD remainder; carry set if DD = 0
;   sdk_rand    -> A, and BC: a pseudo-random 16-bit number (xorshift)
;   rand_below  A = n -> A: a pseudo-random number from 0 to n-1 (n = 0: 0)
;
; All use R0-R4 as scratch.

mul8:
	sta R0                      ; multiplier, shifted right
	stc R1                      ; multiplicand, shifted left
	lda #0
	sta R1+1
	ldb #0
	ldc #0
_m8_loop:
	lsr R0
	jpnc _m8_shift
	lda c                       ; BC += multiplicand
	add R1
	ldc a
	lda b
	adc R1+1
	ldb a
_m8_shift:
	asl R1
	rol R1+1
	lda R0
	jpnz _m8_loop
	rts
