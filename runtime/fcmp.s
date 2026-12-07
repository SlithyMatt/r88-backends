; float comparisons, for both compilers, with libgcc's names and results
; (an int): (libgcc leaves its own out: config/r88/t-r88.)
;   __eqsf2, __nesf2   0 if a == b, nonzero if not or unordered
;   __ltsf2, __lesf2,  -1, 0 or 1 as a < b, a == b, a > b; 1 if
;   __cmpsf2           unordered
;   __gtsf2, __gesf2   the same, but -1 if unordered
;   __unordsf2         1 if a or b is NaN, 0 if not
; +0 and -0 are equal.
;
; a is in BC (bits 15-0) and DD (bits 31-16), b in EE and __r0; the result
; is returned in BC. A, BC, DD, EE, the flags and __r0-__r4 are clobbered,
; as in any call.

A0 = __r1
A1 = __r1+1
A2 = __r2
A3 = __r2+1
B0 = __r3
B1 = __r3+1
B2 = __r4
B3 = __r4+1
NANR = __r0		; the result if unordered: 1, -1, or 0 for __unordsf2
T = __r0+1

; Carry set if the float at X0-X3 is a NaN: |x| > $7F800000
.macro nan_carry x0, x1, x2, x3
	lda \x3
	and #$7F
	sta T
	ldaz
	sub \x0
	ldaz
	sbc \x1
	lda #$80
	sbc \x2
	lda #$7F
	sbc T
.endm

	.section .text.__cmpsf2,"ax"
	.globl __eqsf2
	.type __eqsf2,@function
	.globl __nesf2
	.type __nesf2,@function
	.globl __ltsf2
	.type __ltsf2,@function
	.globl __lesf2
	.type __lesf2,@function
	.globl __cmpsf2
	.type __cmpsf2,@function
	.globl __gtsf2
	.type __gtsf2,@function
	.globl __gesf2
	.type __gesf2,@function
	.globl __unordsf2
	.type __unordsf2,@function
__eqsf2:
__nesf2:
__ltsf2:
__lesf2:
__cmpsf2:
	lda #1
	jmpr .Lcompare
__gtsf2:
__gesf2:
	lda #$FF
	jmpr .Lcompare
__unordsf2:
	ldaz
.Lcompare:
	pha
	lda __r0		; b's top word, before NANR takes its place
	sta B2
	lda __r0+1
	sta B3
	pla
	sta NANR
	stc A0
	stb A1
	exd
	stc A2
	stb A3
	exe
	stc B0
	stb B1

	nan_carry A0, A1, A2, A3
	jpnc 1f
	jmp .Lnan
1:	nan_carry B0, B1, B2, B3
	jpnc 2f
	jmp .Lnan
2:	lda NANR
	jmpz .Leq		; __unordsf2: ordered

	; Both zero, whatever their signs: equal
	lda A3
	ora B3
	and #$7F
	ora A2
	ora A1
	ora A0
	ora B2
	ora B1
	ora B0
	jmpz .Leq

	; Signs differ: the negative one is less
	lda A3
	xor B3
	jmpn .Lbysign

	; Same sign: compare as unsigned integers, which orders magnitudes
	lda A0
	sub B0
	sta T
	lda A1
	sbc B1
	ora T
	sta T
	lda A2
	sbc B2
	ora T
	sta T
	lda A3
	sbc B3
	ora T			; Z if equal; C (a borrow) if |a| < |b|
	jmpz .Leq
	jpnc .Lbigger
	lda A3			; |a| < |b|: a < b if positive
	jmpn .Lgreater
	jmpr .Lless
.Lbigger:
	lda A3			; |a| > |b|: a > b if positive
	jmpn .Lless
	jmpr .Lgreater
.Lbysign:
	lda A3
	jmpn .Lless
.Lgreater:
	ldbz
	ldc #1
	rts
.Lless:
	ldb #$FF
	ldc #$FF
	rts
.Leq:
	ldbz
	ldcz
	rts
.Lnan:
	lda NANR
	jpnz 1f
	lda #1			; __unordsf2: unordered
1:	ldc a
	ldbz
	cpa #$80
	jpnc 2f
	dec b			; -1
2:	rts
	.size __eqsf2, .-__eqsf2
	.size __nesf2, .-__nesf2
	.size __ltsf2, .-__ltsf2
	.size __lesf2, .-__lesf2
	.size __cmpsf2, .-__cmpsf2
	.size __gtsf2, .-__gtsf2
	.size __gesf2, .-__gesf2
	.size __unordsf2, .-__unordsf2

	.section .note.GNU-stack,"",@progbits
