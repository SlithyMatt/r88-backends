; float divide, for both compilers: __divsf3, IEEE single precision,
; rounding to nearest even, with subnormals. A NaN result is the default
; NaN; there are no exception flags. (libgcc leaves its own out:
; config/r88/t-r88.)
;
; a is in BC (bits 15-0) and DD (bits 31-16), b in EE and __r0; the
; quotient is returned in BC and DD. A, BC, DD, EE, the flags and
; __r0-__r7 are clobbered, as in any call. The exponent's range, rounding
; and packing are fpack.s's.
;
; The mantissas, 24 bits with the hidden bit, divide by shift and
; subtract into 32 bits of quotient, with the remainder as sticky.

; a, then its mantissa; then the quotient, for fpack.s
A0 = __r1
A1 = __r1+1
A2 = __r2
A3 = __r2+1
; b, then its mantissa (the divisor)
B0 = __r3
B1 = __r3+1
B2 = __r4
B3 = __r4+1
SA = __r5		; the result's sign, bit 7, for fpack.s
E = __r6		; the result's exponent, 16 bits, signed, for fpack.s
EH = __r7		; a's exponent, then a byte of a difference
EB = __r7+1		; b's exponent, then the other
D0 = __r7
D1 = __r7+1
; The remainder, 25 bits
R0 = __r0
R1 = __r0+1
R2 = __r5+1
R3 = __r4+1

.macro exponent x2, x3, e
	lda \x2
	asl a			; C = the exponent's low bit
	lda \x3
	rol a			; the sign goes out
	sta \e
.endm

; Z: the float at X0-X3 is zero, either sign
.macro is_zero x0, x1, x2, x3
	lda \x3
	and #$7F
	ora \x2
	ora \x1
	ora \x0
.endm

; Z clear: the mantissa bits of the float at X0-X2 aren't all zero
.macro mantissa x0, x1, x2
	lda \x2
	and #$7F
	ora \x1
	ora \x0
.endm

; The mantissa at X0-X2, 24 bits: the hidden bit set unless subnormal
; (exponent 0, taken as 1)
.macro unpack x2, ex
	lda \ex
	jpnz 1f
	lda #1
	sta \ex
	lda \x2
	and #$7F
	jmpr 2f
1:	lda \x2
	ora #$80
2:	sta \x2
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

; Shift a subnormal's mantissa up until its top bit is set, with the
; exponent (E) adjusted by OP each time
.macro normalize x0, x1, x2, op
1:	lda \x2
	jmpn 2f
	asl \x0
	rol \x1
	rol \x2
	\op
	jmpr 1b
2:
.endm

	.section .text.__divsf3,"ax"
	.globl __divsf3
	.type __divsf3,@function
__divsf3:
	lda __r0
	sta B2
	lda __r0+1
	sta B3
	stc A0
	stb A1
	exd
	stc A2
	stb A3
	exe
	stc B0
	stb B1
	lda A3
	xor B3
	and #$80
	sta SA
	exponent A2, A3, EH
	exponent B2, B3, EB

	; Infinity or NaN
	lda EH
	cpa #$FF
	jmpz .Lspecial
	lda EB
	cpa #$FF
	jmpz .Lspecial

	; Zeros: 0 / 0 is NaN, 0 / b is 0, a / 0 is infinity
	is_zero A0, A1, A2, A3
	jpnz 1f
	is_zero B0, B1, B2, B3
	jmpz .Lnan
	jmp __r88_sf_zero
1:	is_zero B0, B1, B2, B3
	jmpz .Linf

	unpack A2, EH
	unpack B2, EB
	; E = ea - eb + 127
	lda EH
	sub EB
	sta E
	ldaz
	sbcz			; 0 or -1
	sta E+1
	lda E
	add #127
	sta E
	lda E+1
	adcz
	sta E+1
	normalize A0, A1, A2, dec_e
	normalize B0, B1, B2, inc_e

	; The remainder starts as a's mantissa, doubled if less than b's, so
	; that the quotient is in [1, 2)
	ldaz
	sta R3
	lda A0
	sta R0
	lda A1
	sta R1
	lda A2
	sta R2
	lda A0
	sub B0
	lda A1
	sbc B1
	lda A2
	sbc B2
	jpnc .Ldivide		; no borrow: a's >= b's
	asl R0
	rol R1
	rol R2
	rol R3
	dec_e

	; 32 bits of quotient into A3-A0: each is 1 if b's mantissa fits in
	; the remainder, which it then leaves; the remainder doubles
.Ldivide:
	ldc #32
.Lbit:
	lda R0
	sub B0
	sta D0
	lda R1
	sbc B1
	sta D1
	lda R2
	sbc B2
	ldb a
	lda R3
	sbcz
	jpnc .Lfits
	clc			; doesn't fit: 0
	jmpr .Lnext
.Lfits:
	sta R3
	stb R2
	lda D1
	sta R1
	lda D0
	sta R0
	sec			; fits: 1
.Lnext:
	rol A0
	rol A1
	rol A2
	rol A3
	asl R0
	rol R1
	rol R2
	rol R3
	dec c
	jpnz .Lbit

	; A remainder is sticky
	lda R0
	ora R1
	ora R2
	ora R3
	jmpz 1f
	lda A0
	ora #1
	sta A0
1:	jmp __r88_sf_finish	; fpack.s: the exponent's range, round, pack

	; An exponent of 255: NaN; inf / inf is NaN, inf / b infinity, and
	; a / inf zero
.Lspecial:
	lda EH
	cpa #$FF
	jpnz .Lbspecial
	mantissa A0, A1, A2
	jpnz .Lnan		; a is NaN
	lda EB
	cpa #$FF
	jpnz .Linf		; inf / finite
	jmpr .Lnan		; inf / inf, or inf / NaN
.Lbspecial:
	mantissa B0, B1, B2
	jpnz .Lnan		; b is NaN
	jmp __r88_sf_zero	; finite / inf
.Linf:
	jmp __r88_sf_inf
.Lnan:
	jmp __r88_sf_nan
	.size __divsf3, .-__divsf3

	.section .note.GNU-stack,"",@progbits
