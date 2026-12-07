; double divide, for both compilers: __divdf3, IEEE double precision,
; rounding to nearest even, with subnormals. A NaN result is the default
; NaN; there are no exception flags. (libgcc leaves its own out:
; config/r88/t-r88.)
;
; a is in BC (bits 15-0), DD, EE and __r0 (bits 63-48), b in __r1-__r4;
; the quotient is returned the same way as a. A, BC, DD, EE, the flags and
; __r0-__r7 are clobbered, as in any call. __r8-__r15 are saved and
; restored (hisave.s). The exponent's range, rounding and packing are
; dpack.s's.
;
; The mantissas, 53 bits with the hidden bit (a subnormal's normalized),
; divide by shift and subtract into 61 bits of quotient, with the
; remainder as sticky.

; a as given, then its mantissa, then the remainder (A0-A6)
A0 = __r12
A1 = __r12+1
A2 = __r13
A3 = __r13+1
A4 = __r14
A5 = __r14+1
A6 = __r15
A7 = __r15+1
; b, then its mantissa (the divisor)
B0 = __r1
B1 = __r1+1
B2 = __r2
B3 = __r2+1
B4 = __r3
B5 = __r3+1
B6 = __r4
B7 = __r4+1
W = __r8		; the quotient, for dpack.s
E = __r0		; the result's exponent, 16 bits, signed, for dpack.s
SA = __r5		; the result's sign, bit 7, for dpack.s
EA = __r6		; the operands' exponents, 16 bits
EB = __r7
; The remainder less the divisor, but for its top byte
D0 = __r5+1
D1 = __r6
D2 = __r6+1
D3 = __r7
D4 = __r7+1
D5 = __r4+1

; The exponent of the double at P0-P7, into E (16 bits)
.macro exponent p, e
	lda \p\()6
	sta \e
	lda \p\()7
	and #$7F
	sta \e+1
	.rept 4
	lsr \e+1
	ror \e
	.endr
.endm

; Z: the exponent at E is 2047 (infinity or NaN)
.macro is_max e
	lda \e
	cpa #$FF
	jpnz 1f
	lda \e+1
	cpa #7
1:
.endm

; Z: the double at P0-P7 is zero, either sign
.macro is_zero p
	lda \p\()7
	and #$7F
	.irp k, 6, 5, 4, 3, 2, 1, 0
	ora \p\()\k
	.endr
.endm

; Z clear: the mantissa bits of the double at P0-P6 aren't all zero
.macro mantissa p
	lda \p\()6
	and #$0F
	.irp k, 5, 4, 3, 2, 1, 0
	ora \p\()\k
	.endr
.endm

; The mantissa at P0-P6, 53 bits: the hidden bit set unless subnormal
; (exponent 0, taken as 1)
.macro unpack p, e
	lda \e
	ora \e+1
	jpnz 1f
	lda #1
	sta \e
	lda \p\()6
	and #$0F
	jmpr 2f
1:	lda \p\()6
	and #$0F
	ora #$10
2:	sta \p\()6
.endm

; E += 1, or -= 1
.macro inc_e
	lda E
	add #1
	sta E
	lda E+1
	adcz
	sta E+1
.endm
.macro dec_e
	lda E
	sub #1
	sta E
	lda E+1
	sbcz
	sta E+1
.endm

; Shift a subnormal's mantissa at P0-P6 up until it has the hidden bit,
; with the exponent (E) adjusted by OP each time
.macro normalize p, op
1:	lda \p\()6
	and #$10
	jpnz 2f
	asl \p\()0
	.irp k, 1, 2, 3, 4, 5, 6
	rol \p\()\k
	.endr
	\op
	jmpr 1b
2:
.endm

	.section .text.__divdf3,"ax"
	.globl __divdf3
	.type __divdf3,@function
__divdf3:
	jsr __r88_save_hi
	stc A0
	stb A1
	exd
	stc A2
	stb A3
	exe
	stc A4
	stb A5
	lda __r0
	sta A6
	lda __r0+1
	sta A7
	xor B7
	and #$80
	sta SA
	exponent A, EA
	exponent B, EB

	; Infinity or NaN
	is_max EA
	jmpz .Lspecial
	is_max EB
	jmpz .Lspecial

	; Zeros: 0 / 0 is NaN, 0 / b is 0, a / 0 is infinity
	is_zero A
	jpnz 1f
	is_zero B
	jmpz .Lnan
	jmp __r88_df_zero
1:	is_zero B
	jmpz .Linf

	unpack A, EA
	unpack B, EB
	; E = ea - eb + 1023
	lda EA
	sub EB
	sta E
	lda EA+1
	sbc EB+1
	sta E+1
	lda E
	add #$FF
	sta E
	lda E+1
	adc #$03
	sta E+1
	normalize A, dec_e
	normalize B, inc_e

	; The remainder starts as a's mantissa, doubled if less than b's, so
	; that the quotient is in [1, 2)
	lda A0
	sub B0
	.irp k, 1, 2, 3, 4, 5, 6
	lda A\k
	sbc B\k
	.endr
	jpnc .Ldivide		; no borrow: a's >= b's
	asl A0
	.irp k, 1, 2, 3, 4, 5, 6
	rol A\k
	.endr
	dec_e

	; 61 bits of quotient into W: each is 1 if b's mantissa fits in the
	; remainder, which it then leaves; the remainder doubles
.Ldivide:
	ldaz
	.irp k, 0, 1, 2, 3, 4, 5, 6, 7
	sta W+\k
	.endr
	ldc #61
.Lbit:
	lda A0
	sub B0
	sta D0
	.irp k, 1, 2, 3, 4, 5
	lda A\k
	sbc B\k
	sta D\k
	.endr
	lda A6
	sbc B6
	jpnc .Lfits
	clc			; doesn't fit: 0
	jmpr .Lnext
.Lfits:
	sta A6
	.irp k, 0, 1, 2, 3, 4, 5
	lda D\k
	sta A\k
	.endr
	sec			; fits: 1
.Lnext:
	rol W
	.irp k, 1, 2, 3, 4, 5, 6, 7
	rol W+\k
	.endr
	asl A0
	.irp k, 1, 2, 3, 4, 5, 6
	rol A\k
	.endr
	dec c
	jmpz 1f
	jmp .Lbit
1:

	; A remainder is sticky
	lda A0
	.irp k, 1, 2, 3, 4, 5, 6
	ora A\k
	.endr
	jmpz 1f
	lda W
	ora #1
	sta W
1:	jmp __r88_df_finish	; dpack.s: the exponent's range, round, pack

	; An exponent of 2047: NaN; inf / inf is NaN, inf / b infinity, and
	; a / inf zero
.Lspecial:
	is_max EA
	jpnz .Lbspecial
	mantissa A
	jpnz .Lnan		; a is NaN
	is_max EB
	jpnz .Linf		; inf / finite
	jmpr .Lnan		; inf / inf, or inf / NaN
.Lbspecial:
	mantissa B
	jpnz .Lnan		; b is NaN
	jmp __r88_df_zero	; finite / inf
.Linf:
	jmp __r88_df_inf
.Lnan:
	jmp __r88_df_nan
	.size __divdf3, .-__divdf3

	.section .note.GNU-stack,"",@progbits
