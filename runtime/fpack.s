; The end of the float routines (fadd.s, fmul.s, fdiv.s): the exponent's
; range, rounding a result and packing it into BC and DD, and the special
; results. Each routine jumps here with its own caller's return address
; on the stack, so these are in the main code bank (.text.fixed.*), where
; a jump from any bank reaches.
;
; In the caller-saved pseudo-registers:
;   __r1-__r2  the mantissa, 32 bits: the 24 of the result (the hidden
;              bit at the top) and 8 below for rounding, the lowest of
;              them sticky
;   __r0       the biased exponent, 1-255 (1 also for a subnormal, whose
;              mantissa's top bit is clear; 255 is infinity)
;   __r5       the sign, in bit 7
; and for __r88_sf_finish, instead of __r0:
;   __r6       the biased exponent, 16 bits, signed: any value

A0 = __r1
A1 = __r1+1
A2 = __r2
A3 = __r2+1
EA = __r0
STK = __r0+1		; sticky, while a tiny result shifts right
SA = __r5
E = __r6
T = __r6+1

	.section .text.fixed.__r88_sf_pack,"ax"

; The exponent in E: 255 or more is infinity; below 1, the mantissa
; shifts right (keeping what goes out as sticky) to make a subnormal of
; exponent 1. Then round and pack.
	.globl __r88_sf_finish
	.type __r88_sf_finish,@function
__r88_sf_finish:
	lda E+1
	jmpn .Ltiny
	jmpz 1f
	jmp __r88_sf_inf
1:	lda E
	jmpz .Ltiny
	cpa #$FF
	jmpz __r88_sf_inf
	sta EA
	jmpr __r88_sf_round
.Ltiny:
	lda #1			; shift by 1 - E
	sub E
	ldc a
	ldaz
	sbc E+1
	jpnz .Lgone		; 256 or more
	cpc #32
	jpnc .Lshift
.Lgone:
	ldaz			; all below the last bit: only sticky
	sta A3
	sta A2
	sta A1
	lda #1
	sta A0
	jmpr .Lsubnormal
.Lshift:
	ldaz
	sta STK
.Lbytes:
	cpc #8
	jpnc .Lbits
	lda STK
	ora A0
	sta STK
	lda A1
	sta A0
	lda A2
	sta A1
	lda A3
	sta A2
	ldaz
	sta A3
	lda c
	sub #8
	ldc a
	jmpr .Lbytes
.Lbits:
	cpcz
	jmpz .Lsticky
.Lbit:
	lsr A3
	ror A2
	ror A1
	ror A0
	jpnc 1f
	lda #1
	sta STK
1:	dec c
	jpnz .Lbit
.Lsticky:
	lda STK
	jmpz .Lsubnormal
	lda A0
	ora #1
	sta A0
.Lsubnormal:
	lda #1
	sta EA
	; (on into __r88_sf_round)
	.size __r88_sf_finish, .-__r88_sf_finish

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
