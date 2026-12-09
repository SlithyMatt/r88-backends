; float multiply, for both compilers: __mulsf3, IEEE single precision,
; rounding to nearest even, with subnormals. A NaN result is the default
; NaN; there are no exception flags. (libgcc leaves its own out:
; config/r88/t-r88.)
;
; a is in BC (bits 15-0) and DD (bits 31-16), b in EE and __r0; the
; product is returned in BC and DD. A, BC, DD, EE, the flags and
; __r0-__r7 are clobbered, as in any call. The exponent's range,
; rounding and packing are fpack.s's.
;
; The mantissas, 24 bits with the hidden bit, multiply by shift and add
; into 48 bits, whose top 32 (with the rest as sticky) are rounded.

; The operands, low byte first: as given, then their 24-bit mantissas;
; then the product's top 32 bits, for fpack.s
A0 = __r1
A1 = __r1+1
A2 = __r2
A3 = __r2+1
; b, then the multiplier, then the product's low 24 bits
B0 = __r3
B1 = __r3+1
B2 = __r4
B3 = __r4+1
EA = __r0		; the result's biased exponent, for fpack.s
SA = __r5		; the result's sign, bit 7, for fpack.s
H2 = __r5+1		; the product's high 24 bits
E = __r6		; the result's exponent, 16 bits, signed
EB = __r7		; the operands' exponents, then the product's
EH = __r7+1		;  middle bytes
H0 = __r7
H1 = __r7+1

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

; C: the float at X0-X2 with exponent EX is a NaN
.macro nan_test x0, x1, x2, ex
	lda \ex
	cpa #$FF
	jpnz 1f
	lda \x2
	and #$7F
	ora \x1
	ora \x0
	jpnz 2f
1:	clc
	jmpr 3f
2:	sec
3:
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

; Shift a subnormal's mantissa up until its top bit is set, taking one
; from E each time
.macro normalize x0, x1, x2
1:	lda \x2
	jmpn 2f
	asl \x0
	rol \x1
	rol \x2
	lda E
	sub #1
	sta E
	lda E+1
	sbcz
	sta E+1
	jmpr 1b
2:
.endm

	.section .text.__mulsf3,"ax"
	.globl __mulsf3
	.type __mulsf3,@function
__mulsf3:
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
	exponent A2, A3, EH	; (EH: a's, for now)
	exponent B2, B3, EB

	; Infinity or NaN
	lda EH
	cpa #$FF
	jmpz .Lspecial
	lda EB
	cpa #$FF
	jmpz .Lspecial

	; A zero: zero
	is_zero A0, A1, A2, A3
	jmpz .Lzero
	is_zero B0, B1, B2, B3
	jmpz .Lzero

	; Put a byte-aligned mantissa in the multiplier when only one has one.
	lda B0
	jpnz .Lcheck_a_low
	jmpr .Loperands_ordered
.Lcheck_a_low:
	lda A0
	jpnz .Loperands_ordered
	.irp k, 0, 1, 2, 3
	lda A\k
	ldb B\k
	sta B\k
	stb A\k
	.endr
	lda EH
	ldb EB
	sta EB
	stb EH
.Loperands_ordered:
	unpack A2, EH
	unpack B2, EB
	; E = ea + eb - 127
	lda EH
	add EB
	sta E
	ldaz
	adcz
	sta E+1
	lda E
	sub #127
	sta E
	lda E+1
	sbcz
	sta E+1
	normalize A0, A1, A2
	normalize B0, B1, B2

	; H:B = A * B, 24 bits by 24: for each bit of B, from the bottom, add
	; A to H if it's set, then shift H:B right one (the carry going in)
	ldaz
	sta H0
	sta H1
	sta H2
	ldc #24
.Lmul:
	lda B0
	jpnz .Lmul_bit
	cpc #8
	jpnc .Lmul_bit
	; A zero low byte means eight no-add rounds: shift H:B by one byte.
	lda B1
	sta B0
	lda B2
	sta B1
	lda H0
	sta B2
	lda H1
	sta H0
	lda H2
	sta H1
	ldaz
	sta H2
	lda c
	sub #8
	ldc a
	jmpr .Lmul
.Lmul_bit:
	lsr a			; C = the bit
	jpnc .Lnoadd
	lda H0
	add A0
	sta H0
	lda H1
	adc A1
	sta H1
	lda H2
	adc A2
	sta H2
.Lnoadd:
	ror H2
	ror H1
	ror H0
	ror B2
	ror B1
	ror B0
	dec c
	jpnz .Lmul

	; Mantissas in [1, 2) make a product in [1, 4): bring its top bit to
	; the top, or take it as one more in the exponent
	lda H2
	jmpn .Ltop
	asl B0
	rol B1
	rol B2
	rol H0
	rol H1
	rol H2
	jmpr .Lnormal
.Ltop:
	lda E
	add #1
	sta E
	lda E+1
	adcz
	sta E+1
.Lnormal:
	; The top 32 bits for rounding, the rest as sticky
	lda B1
	ora B0
	jmpz 1f
	lda B2
	ora #1
	sta B2
1:	lda H2
	sta A3
	lda H1
	sta A2
	lda H0
	sta A1
	lda B2
	sta A0

	jmp __r88_sf_finish	; fpack.s: the exponent's range, round, pack

	; An exponent of 255: NaN, or infinity, which times zero is NaN
.Lspecial:
	nan_test A0, A1, A2, EH
	jpnc 1f
	jmp __r88_sf_nan
1:	nan_test B0, B1, B2, EB
	jpnc 2f
	jmp __r88_sf_nan
2:	is_zero A0, A1, A2, A3
	jpnz 3f
	jmp __r88_sf_nan
3:	is_zero B0, B1, B2, B3
	jpnz .Linf
	jmp __r88_sf_nan
.Linf:
	jmp __r88_sf_inf
.Lzero:
	jmp __r88_sf_zero
	.size __mulsf3, .-__mulsf3

	.section .note.GNU-stack,"",@progbits
