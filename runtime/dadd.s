; double add and subtract, for both compilers: __adddf3 and __subdf3,
; IEEE double precision, rounding to nearest even, with subnormals. A NaN
; result is the default NaN, $7FF8000000000000; there are no exception
; flags. (libgcc leaves its own out: config/r88/t-r88.)
;
; a is in BC (bits 15-0), DD, EE and __r0 (bits 63-48), b in __r1-__r4;
; the sum is returned the same way as a. A, BC, DD, EE, the flags and
; __r0-__r7 are clobbered, as in any call. __r8-__r15 are saved and
; restored (hisave.s). Rounding and packing are dpack.s's.
;
; Each operand's mantissa is kept in 64 bits: bits 63-61 clear, the 53
; bits of the mantissa (the hidden bit, bit 60, included), and below them
; 8 bits for rounding, whose lowest is sticky (set if anything nonzero was
; shifted out).

; The operands, low byte first: as given, then their mantissas. a's is
; dpack.s's W.
A0 = __r8
A1 = __r8+1
A2 = __r9
A3 = __r9+1
A4 = __r10
A5 = __r10+1
A6 = __r11
A7 = __r11+1
B0 = __r1
B1 = __r1+1
B2 = __r2
B3 = __r2+1
B4 = __r3
B5 = __r3+1
B6 = __r4
B7 = __r4+1
; Their biased exponents, 16 bits (a subnormal's is taken as 1); a's is
; dpack.s's E
EA = __r0
EB = __r6
SA = __r5		; the sign of the result: a's, once |a| >= |b|
SUBF = __r5+1		; bit 7: the signs differ, so the mantissas subtract
STK = __r7		; sticky, while b's mantissa is shifted right
T = __r7+1

; Swap a byte of a with the same byte of b
.macro swap x, y
	lda \x
	ldb \y
	sta \y
	stb \x
.endm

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

; To TARGET if the exponent at E is 2047 (infinity or NaN)
.macro if_max e, target
	lda \e
	cpa #$FF
	jpnz 1f
	lda \e+1
	cpa #7
	jpnz 1f
	jmp \target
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

; The mantissa of the double at P0-P7, in place, 64 bits as above. A
; subnormal (exponent 0) has no hidden bit and exponent 1.
.macro unpack p, e
	lda \p\()6
	and #$0F
	sta T
	lda \e
	ora \e+1
	jpnz 1f
	lda #1
	sta \e
	jmpr 2f
1:	lda T
	ora #$10
	sta T
2:	lda T
	sta \p\()7
	.irp k, 6, 5, 4, 3, 2, 1
	lda \p\()\k - 1
	sta \p\()\k
	.endr
	ldaz
	sta \p\()0
.endm

	.section .text.__adddf3,"ax"
	.globl __subdf3
	.type __subdf3,@function
	.globl __adddf3
	.type __adddf3,@function
; a - b is a + -b
__subdf3:
	lda B7
	xor #$80
	sta B7
__adddf3:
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
	exponent A, EA
	exponent B, EB

	; Infinity or NaN
	if_max EA, .Lspecial
	if_max EB, .Lspecial

	; Zeros: a + 0 is a, 0 + b is b, and two zeros are -0 only if both are
	is_zero A
	jpnz .Lanz
	is_zero B
	jmpz .Lzeros
	jmp __r88_df_retb
.Lzeros:
	lda A7
	and B7
	sta A7
	jmp __r88_df_retw
.Lanz:
	is_zero B
	jpnz 1f
	jmp __r88_df_retw
1:
	; Make |a| >= |b|
	lda A7
	and #$7F
	sta T
	lda B7
	and #$7F
	sta STK
	lda A0
	sub B0
	.irp k, 1, 2, 3, 4, 5, 6
	lda A\k
	sbc B\k
	.endr
	lda T
	sbc STK
	jpnc .Lordered		; no borrow: |a| >= |b|
	.irp k, 0, 1, 2, 3, 4, 5, 6, 7
	swap A\k, B\k
	.endr
	swap EA, EB
	swap EA+1, EB+1
.Lordered:
	lda A7
	and #$80
	sta SA
	lda A7
	xor B7
	sta SUBF
	unpack A, EA
	unpack B, EB

	; Align b's mantissa with a's: shift it right by EA - EB
	lda EA
	sub EB
	ldc a
	lda EA+1
	sbc EB+1
	jpnz .Lfar
	cpc #64
	jpnc .Lshift
.Lfar:
	ldaz			; b is all below a's last bit: only sticky
	.irp k, 1, 2, 3, 4, 5, 6, 7
	sta B\k
	.endr
	lda #1
	sta B0
	jmp .Laligned
.Lshift:
	ldaz
	sta STK
.Lbytes:
	cpc #8
	jpnc .Lbits
	lda STK
	ora B0
	sta STK
	.irp k, 0, 1, 2, 3, 4, 5, 6
	lda B\k + 1
	sta B\k
	.endr
	ldaz
	sta B7
	lda c
	sub #8
	ldc a
	jmpr .Lbytes
.Lbits:
	cpcz
	jmpz .Lsticky
.Lbit:
	lsr B7
	.irp k, 6, 5, 4, 3, 2, 1, 0
	ror B\k
	.endr
	jpnc 1f
	lda #1
	sta STK
1:	dec c
	jpnz .Lbit
.Lsticky:
	lda STK
	jmpz .Laligned
	lda B0
	ora #1
	sta B0
.Laligned:
	lda SUBF
	jmpn .Lsub

	; Same signs: add, and if it reaches bit 61, shift right one
	lda A0
	add B0
	sta A0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	lda A\k
	adc B\k
	sta A\k
	.endr
	lda A7
	and #$20
	jmpz .Lfinish
	lsr A7
	.irp k, 6, 5, 4, 3, 2, 1, 0
	ror A\k
	.endr
	jpnc 1f
	lda A0
	ora #1			; sticky
	sta A0
1:	lda EA
	add #1
	sta EA
	lda EA+1
	adcz
	sta EA+1
.Lfinish:
	jmp __r88_df_finish	; dpack.s: 2047 is infinity; round, pack

	; Signs differ: subtract (|a| >= |b|), then normalize
.Lsub:
	lda A0
	sub B0
	sta A0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	lda A\k
	sbc B\k
	sta A\k
	.endr
	.irp k, 6, 5, 4, 3, 2, 1, 0
	ora A\k
	.endr
	jpnz .Lnorm
	sta SA			; x - x is +0
	jmp __r88_df_zero
.Lnorm:
	lda A7
	and #$10
	jpnz .Lround		; the hidden bit is set
	lda EA+1
	jpnz 1f
	lda EA
	cpa #2
	jpnc .Lround		; exponent 1: subnormal
1:	lda EA
	sub #1
	sta EA
	lda EA+1
	sbcz
	sta EA+1
	asl A0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	rol A\k
	.endr
	jmpr .Lnorm
.Lround:
	jmp __r88_df_round	; dpack.s: round, pack and return

	; An exponent of 2047: infinity or NaN
.Lspecial:
	if_max EA, .Laspecial
	jmpr .Lbspecial
.Laspecial:
	mantissa A
	jpnz .Lnan
	if_max EB, .Lboth
	jmpr .Lret_a		; inf + finite
.Lboth:
	mantissa B
	jpnz .Lnan
	lda A7
	xor B7
	jmpn .Lnan		; inf - inf
	jmpr .Lret_a
.Lbspecial:
	mantissa B
	jpnz .Lnan
	jmpr .Lret_b		; finite + inf
.Lnan:
	jmp __r88_df_nan
.Lret_a:
	jmp __r88_df_retw
.Lret_b:
	jmp __r88_df_retb

	.size __adddf3, .-__adddf3
	.size __subdf3, .-__subdf3

	.section .note.GNU-stack,"",@progbits
