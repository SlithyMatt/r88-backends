; The end of the float routines (fadd.s, fmul.s): rounding a result and
; packing it into BC and DD, and the special results. Each routine jumps
; here with its own caller's return address on the stack, so these are in
; the main code bank (.text.fixed.*), where a jump from any bank reaches.
;
; In the caller-saved pseudo-registers:
;   __r1-__r2  the mantissa, 32 bits: the 24 of the result (the hidden
;              bit at the top) and 8 below for rounding, the lowest of
;              them sticky
;   __r0       the biased exponent, 1-255 (1 also for a subnormal, whose
;              mantissa's top bit is clear; 255 is infinity)
;   __r5       the sign, in bit 7

A0 = __r1
A1 = __r1+1
A2 = __r2
A3 = __r2+1
EA = __r0
SA = __r5
T = __r6+1

	.section .text.fixed.__r88_sf_pack,"ax"

; Round to nearest, ties to even, on the low byte, then pack
	.globl __r88_sf_round
	.type __r88_sf_round,@function
__r88_sf_round:
	lda A0
	cpa #$80
	jpnc .Lpack		; below half
	jpnz .Lup		; above half
	lda A1
	lsr a
	jpnc .Lpack		; a tie, and already even
.Lup:
	lda A1
	add #1
	sta A1
	lda A2
	adcz
	sta A2
	lda A3
	adcz
	sta A3
	jpnc .Lpack
	lda #$80		; 2^24: one more in the exponent
	sta A3
	lda EA
	add #1
	sta EA

	; sign | (exponent - 1) << 23 + mantissa: the hidden bit adds the
	; last 1 to the exponent, and a subnormal (exponent 1, no hidden
	; bit) gets 0. An exponent of 255 is infinity, mantissa 0.
.Lpack:
	lda EA
	dec a
	lsr a			; C = its low bit
	sta T
	ldaz
	ror a			; that bit, at the top
	add A3
	ldc a
	lda T
	adcz
	ora SA
	ldb a
	exd
	ldb A2
	ldc A1
	rts
	.size __r88_sf_round, .-__r88_sf_round

; Infinity, with the sign
	.globl __r88_sf_inf
	.type __r88_sf_inf,@function
__r88_sf_inf:
	lda #$7F
	ora SA
	ldb a
	ldc #$80
	exd
	ldbz
	ldcz
	rts
	.size __r88_sf_inf, .-__r88_sf_inf

; Zero, with the sign
	.globl __r88_sf_zero
	.type __r88_sf_zero,@function
__r88_sf_zero:
	lda SA
	and #$80
	ldb a
	ldcz
	exd
	ldbz
	ldcz
	rts
	.size __r88_sf_zero, .-__r88_sf_zero

; The default NaN, $7FC00000
	.globl __r88_sf_nan
	.type __r88_sf_nan,@function
__r88_sf_nan:
	ldb #$7F
	ldc #$C0
	exd
	ldbz
	ldcz
	rts
	.size __r88_sf_nan, .-__r88_sf_nan

	.section .note.GNU-stack,"",@progbits
