; double multiply, for both compilers: __muldf3, IEEE double precision,
; rounding to nearest even, with subnormals. A NaN result is the default
; NaN; there are no exception flags. (libgcc leaves its own out:
; config/r88/t-r88.)
;
; a is in BC (bits 15-0), DD, EE and __r0 (bits 63-48), b in __r1-__r4;
; the product is returned the same way as a. A, BC, DD, EE, the flags and
; __r0-__r7 are clobbered, as in any call. __r8-__r15 are saved and
; restored (hisave.s). The exponent's range, rounding and packing are
; dpack.s's.
;
; The mantissas, 53 bits with the hidden bit, are shifted up to fill 56
; (so a subnormal's is normalized too), and multiply by shift and add into
; 112 bits, whose top 61 (with the rest as sticky) are rounded.

; a as given, then its mantissa (A0-A6)
A0 = __r12
A1 = __r12+1
A2 = __r13
A3 = __r13+1
A4 = __r14
A5 = __r14+1
A6 = __r15
A7 = __r15+1
; b, then its mantissa, the multiplier, then the product's low 56 bits
B0 = __r1
B1 = __r1+1
B2 = __r2
B3 = __r2+1
B4 = __r3
B5 = __r3+1
B6 = __r4
B7 = __r4+1
; The product's high 56 bits, under its top 64 for dpack.s (W)
W = __r8
H0 = __r8+1
H1 = __r9
H2 = __r9+1
H3 = __r10
H4 = __r10+1
H5 = __r11
H6 = __r11+1
E = __r0		; the result's exponent, 16 bits, signed, for dpack.s
SA = __r5		; the result's sign, bit 7, for dpack.s
T = __r5+1
EA = __r6		; the operands' exponents, 16 bits
EB = __r7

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

; Shift the mantissa at P0-P6 up until its top bit is set, taking one
; from E each time
.macro normalize p
1:	lda \p\()6
	jmpn 2f
	asl \p\()0
	.irp k, 1, 2, 3, 4, 5, 6
	rol \p\()\k
	.endr
	lda E
	sub #1
	sta E
	lda E+1
	sbcz
	sta E+1
	jmpr 1b
2:
.endm

	.section .text.__muldf3,"ax"
	.globl __muldf3
	.type __muldf3,@function
__muldf3:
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

	; A zero: zero
	is_zero A
	jmpz .Lzero
	is_zero B
	jmpz .Lzero

	; Put a byte-aligned mantissa in the multiplier when only one has one.
	lda B0
	jpnz .Lcheck_a_low
	jmpr .Loperands_ordered
.Lcheck_a_low:
	lda A0
	jpnz .Loperands_ordered
	.irp k, 0, 1, 2, 3, 4, 5, 6, 7
	lda A\k
	ldb B\k
	sta B\k
	stb A\k
	.endr
	lda EA
	ldb EB
	sta EB
	stb EA
	lda EA+1
	ldb EB+1
	sta EB+1
	stb EA+1
.Loperands_ordered:
	unpack A, EA
	unpack B, EB
	; E = ea + eb - 1023, and 6 more for the 3 shifts up that each normal
	; mantissa takes to fill 56 bits
	lda EA
	add EB
	sta E
	lda EA+1
	adc EB+1
	sta E+1
	lda E
	sub #$F9			; 1017 = $3F9
	sta E
	lda E+1
	sbc #$03
	sta E+1
	normalize A
	normalize B

	; H:B = A * B, 56 bits by 56: for each bit of B, from the bottom, add
	; A to H if it's set, then shift H:B right one (the carry going in)
	ldaz
	.irp k, 0, 1, 2, 3, 4, 5, 6
	sta H\k
	.endr
	ldc #56
.Lmul:
	lda B0
	jpnz .Lmul_bit
	cpc #8
	jpnc .Lmul_bit
	; A zero low byte means eight no-add rounds: shift H:B by one byte.
	.irp k, 0, 1, 2, 3, 4, 5
	lda B\k + 1
	sta B\k
	.endr
	lda H0
	sta B6
	.irp k, 0, 1, 2, 3, 4, 5
	lda H\k + 1
	sta H\k
	.endr
	ldaz
	sta H6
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
	.irp k, 1, 2, 3, 4, 5, 6
	lda H\k
	adc A\k
	sta H\k
	.endr
.Lnoadd:
	.irp x, H6, H5, H4, H3, H2, H1, H0, B6, B5, B4, B3, B2, B1, B0
	ror \x
	.endr
	dec c
	jmpz 1f
	jmp .Lmul
1:

	; Mantissas in [1, 2) make a product in [1, 4): bring its top bit to
	; the top, or take it as one more in the exponent
	lda H6
	jmpn .Ltop
	asl B0
	.irp x, B1, B2, B3, B4, B5, B6, H0, H1, H2, H3, H4, H5, H6
	rol \x
	.endr
	jmpr .Lnormal
.Ltop:
	lda E
	add #1
	sta E
	lda E+1
	adcz
	sta E+1
.Lnormal:
	; The top 64 bits, shifted right 3 to put the top bit at bit 60 for
	; dpack.s, the rest as sticky
	lda B6
	sta W
	and #$07
	.irp k, 5, 4, 3, 2, 1, 0
	ora B\k
	.endr
	sta T
	.rept 3
	lsr H6
	.irp x, H5, H4, H3, H2, H1, H0, W
	ror \x
	.endr
	.endr
	lda T
	jmpz 1f
	lda W
	ora #1
	sta W
1:	jmp __r88_df_finish	; dpack.s: the exponent's range, round, pack

	; An exponent of 2047: NaN, or infinity, which times zero is NaN
.Lspecial:
	is_max EA
	jpnz 1f
	mantissa A
	jpnz .Lnan
1:	is_max EB
	jpnz 2f
	mantissa B
	jpnz .Lnan
2:	is_zero A
	jmpz .Lnan
	is_zero B
	jmpz .Lnan
	jmp __r88_df_inf
.Lzero:
	jmp __r88_df_zero
.Lnan:
	jmp __r88_df_nan
	.size __muldf3, .-__muldf3

	.section .note.GNU-stack,"",@progbits
