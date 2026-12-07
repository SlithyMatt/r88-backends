; float add and subtract, for both compilers: __addsf3 and __subsf3,
; IEEE single precision, rounding to nearest even, with subnormals.
; A NaN result is the default NaN, $7FC00000; there are no exception
; flags. (libgcc leaves its own out: config/r88/t-r88.)
;
; a is in BC (bits 15-0) and DD (bits 31-16), b in EE and __r0; the sum
; is returned in BC and DD. A, BC, DD, EE, the flags and __r0-__r7 are
; clobbered, as in any call.
;
; The work is done in the caller-saved pseudo-registers. Each operand's
; mantissa is kept in 32 bits: the 24 bits of the mantissa (the hidden
; bit included) at the top, and below them 8 bits for rounding, whose
; lowest is sticky (set if anything nonzero was shifted out).

; The operands, low byte first: as given, then their mantissas
A0 = __r1
A1 = __r1+1
A2 = __r2
A3 = __r2+1
B0 = __r3
B1 = __r3+1
B2 = __r4
B3 = __r4+1
; Their biased exponents (a subnormal's is taken as 1)
EA = __r0
EB = __r0+1
SA = __r5		; the sign of the result: a's, once |a| >= |b|
SUBF = __r5+1		; bit 7: the signs differ, so the mantissas subtract
STK = __r6		; sticky, while b's mantissa is shifted right
T = __r6+1
T2 = __r7

; Swap a byte of a with the same byte of b
.macro swap x, y
	lda \x
	ldb \y
	sta \y
	stb \x
.endm

; The exponent of the float at X0-X3, into E
.macro exponent x2, x3, e
	lda \x2
	asl a			; C = the exponent's low bit
	lda \x3
	rol a			; the sign goes out
	sta \e
.endm

; Whether the float at X0-X3 is zero, either sign: Z
.macro is_zero x0, x1, x2, x3
	lda \x3
	and #$7F
	ora \x2
	ora \x1
	ora \x0
.endm

; The mantissa of the float at X0-X3, in place: X3-X1 the 24 bits, X0
; zero. A subnormal (exponent 0) has no hidden bit and exponent 1.
.macro unpack x0, x1, x2, x3, e
	lda \e
	jpnz 1f
	lda #1
	sta \e
	lda \x2
	and #$7F
	jmpr 2f
1:	lda \x2
	ora #$80
2:	sta \x3
	lda \x1
	sta \x2
	lda \x0
	sta \x1
	ldaz
	sta \x0
.endm

	.section .text.__addsf3,"ax"
	.globl __subsf3
	.type __subsf3,@function
	.globl __addsf3
	.type __addsf3,@function
; a - b is a + -b
__subsf3:
	lda __r0+1
	xor #$80
	sta __r0+1
__addsf3:
	stc A0
	stb A1
	exd
	stc A2
	stb A3
	lda __r0
	sta B2
	lda __r0+1
	sta B3
	exe
	stc B0
	stb B1
	exponent A2, A3, EA
	exponent B2, B3, EB

	; Infinity or NaN
	lda EA
	cpa #$FF
	jmpz .Lspecial
	lda EB
	cpa #$FF
	jmpz .Lspecial

	; Zeros: a + 0 is a, 0 + b is b, and two zeros are -0 only if both are
	is_zero A0, A1, A2, A3
	jpnz .Lanz
	is_zero B0, B1, B2, B3
	jmpz .Lzeros
	jmp .Lret_b
.Lzeros:
	lda A3
	and B3
	sta A3
	jmp .Lret_a
.Lanz:
	is_zero B0, B1, B2, B3
	jmpz .Lret_a

	; Make |a| >= |b|
	lda A3
	and #$7F
	sta T
	lda B3
	and #$7F
	sta T2
	lda A0
	sub B0
	lda A1
	sbc B1
	lda A2
	sbc B2
	lda T
	sbc T2
	jpnc .Lordered		; no borrow: |a| >= |b|
	swap A0, B0
	swap A1, B1
	swap A2, B2
	swap A3, B3
	swap EA, EB
.Lordered:
	lda A3
	and #$80
	sta SA
	lda A3
	xor B3
	sta SUBF
	unpack A0, A1, A2, A3, EA
	unpack B0, B1, B2, B3, EB

	; Align b's mantissa with a's: shift it right by EA - EB
	lda EA
	sub EB
	ldc a
	cpc #32
	jpnc .Lshift
	ldaz			; b is all below a's last bit: only sticky
	sta B3
	sta B2
	sta B1
	lda #1
	sta B0
	jmpr .Laligned
.Lshift:
	ldaz
	sta STK
.Lbytes:
	cpc #8
	jpnc .Lbits
	lda STK
	ora B0
	sta STK
	lda B1
	sta B0
	lda B2
	sta B1
	lda B3
	sta B2
	ldaz
	sta B3
	lda c
	sub #8
	ldc a
	jmpr .Lbytes
.Lbits:
	cpcz
	jmpz .Lsticky
.Lbit:
	lsr B3
	ror B2
	ror B1
	ror B0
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

	; Same signs: add, and if it carries, shift right one
	lda A0
	add B0
	sta A0
	lda A1
	adc B1
	sta A1
	lda A2
	adc B2
	sta A2
	lda A3
	adc B3
	sta A3
	jpnc .Lround
	ror A3			; the carry comes in at the top
	ror A2
	ror A1
	ror A0
	jpnc 1f
	lda A0
	ora #1			; sticky
	sta A0
1:	lda EA
	add #1
	sta EA
	cpa #$FF
	jmpz .Linf
	jmpr .Lround

	; Signs differ: subtract (|a| >= |b|), then normalize
.Lsub:
	lda A0
	sub B0
	sta A0
	lda A1
	sbc B1
	sta A1
	lda A2
	sbc B2
	sta A2
	lda A3
	sbc B3
	sta A3
	ora A2
	ora A1
	ora A0
	jmpz .Lzero		; x - x is +0
.Lnorm:
	lda A3
	jmpn .Lround		; the top bit is set
	lda EA
	cpa #2
	jpnc .Lround		; exponent 1: subnormal
	sub #1
	sta EA
	asl A0
	rol A1
	rol A2
	rol A3
	jmpr .Lnorm

	; Round to nearest, ties to even, on the low byte
.Lround:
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

.Linf:
	lda #$7F
	ora SA
	ldb a
	ldc #$80
	exd
	ldbz
	ldcz
	rts

.Lzero:
	ldbz
	ldcz
	exd
	ldbz
	ldcz
	rts

.Lnan:
	ldb #$7F
	ldc #$C0
	exd
	ldbz
	ldcz
	rts

.Lret_a:
	ldb A3
	ldc A2
	exd
	ldb A1
	ldc A0
	rts

.Lret_b:
	ldb B3
	ldc B2
	exd
	ldb B1
	ldc B0
	rts

	; An exponent of 255: infinity or NaN
.Lspecial:
	lda EA
	cpa #$FF
	jpnz .Lbspecial
	lda A2			; a's mantissa
	and #$7F
	ora A1
	ora A0
	jpnz .Lnan
	lda EB
	cpa #$FF
	jpnz .Lret_a		; inf + finite
	lda B2
	and #$7F
	ora B1
	ora B0
	jpnz .Lnan
	lda A3
	xor B3
	jmpn .Lnan		; inf - inf
	jmpr .Lret_a
.Lbspecial:
	lda B2
	and #$7F
	ora B1
	ora B0
	jpnz .Lnan
	jmpr .Lret_b		; finite + inf

	.size __addsf3, .-__addsf3
	.size __subsf3, .-__subsf3

	.section .note.GNU-stack,"",@progbits
