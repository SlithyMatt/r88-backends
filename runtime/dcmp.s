; double comparisons, for both compilers, with libgcc's names and results
; (an int): (libgcc leaves its own out: config/r88/t-r88.)
;   __eqdf2, __nedf2   0 if a == b, nonzero if not or unordered
;   __ltdf2, __ledf2,  -1, 0 or 1 as a < b, a == b, a > b; 1 if
;   __cmpdf2           unordered
;   __gtdf2, __gedf2   the same, but -1 if unordered
;   __unorddf2         1 if a or b is NaN, 0 if not
; +0 and -0 are equal.
;
; a is in BC (bits 15-0), DD, EE and __r0 (bits 63-48), b in __r1-__r4;
; the result is returned in BC. A, BC, DD, EE, the flags and __r0-__r7 are
; clobbered, as in any call. The result if unordered (1, -1, or 0 for
; __unorddf2) is kept in C.

; a, low byte first
A0 = __r5
A1 = __r5+1
A2 = __r6
A3 = __r6+1
A4 = __r7
A5 = __r7+1
A6 = __r0
A7 = __r0+1
; b
B0 = __r1
B1 = __r1+1
B2 = __r2
B3 = __r2+1
B4 = __r3
B5 = __r3+1
B6 = __r4
B7 = __r4+1

; To TARGET if the double at P0-P7 is a NaN: an exponent of 2047, and a
; mantissa that isn't zero
.macro if_nan p, target
	lda \p\()7
	and #$7F
	cpa #$7F
	jpnz 1f
	lda \p\()6
	cpa #$F0
	jpnc 1f			; below $F0
	and #$0F
	ora \p\()5
	ora \p\()4
	ora \p\()3
	ora \p\()2
	ora \p\()1
	ora \p\()0
	jmpz 1f
	jmp \target
1:
.endm

	.section .text.__cmpdf2,"ax"
	.globl __eqdf2
	.type __eqdf2,@function
	.globl __nedf2
	.type __nedf2,@function
	.globl __ltdf2
	.type __ltdf2,@function
	.globl __ledf2
	.type __ledf2,@function
	.globl __cmpdf2
	.type __cmpdf2,@function
	.globl __gtdf2
	.type __gtdf2,@function
	.globl __gedf2
	.type __gedf2,@function
	.globl __unorddf2
	.type __unorddf2,@function
__eqdf2:
__nedf2:
__ltdf2:
__ledf2:
__cmpdf2:
	lda #1
	jmpr .Lcompare
__gtdf2:
__gedf2:
	lda #$FF
	jmpr .Lcompare
__unorddf2:
	ldaz
.Lcompare:
	stc A0
	stb A1
	exd
	stc A2
	stb A3
	exe
	stc A4
	stb A5
	ldc a			; the result if unordered

	if_nan A, .Lnan
	if_nan B, .Lnan
	lda c
	jmpz .Leq		; __unorddf2: ordered

	; Both zero, whatever their signs: equal
	lda A7
	ora B7
	and #$7F
	.irp k, 0, 1, 2, 3, 4, 5, 6
	ora A\k
	ora B\k
	.endr
	jmpz .Leq

	; Signs differ: the negative one is less
	lda A7
	xor B7
	jmpn .Lbysign

	; Same sign: compare as unsigned integers, from the top byte down,
	; which orders magnitudes
	.irp k, 7, 6, 5, 4, 3, 2, 1, 0
	lda A\k
	sub B\k
	jpnz .Ldiffer
	.endr
	jmpr .Leq
.Ldiffer:
	jpnc .Lbigger		; no borrow: |a| > |b|
	lda A7			; |a| < |b|: a < b if positive
	jmpn .Lgreater
	jmpr .Lless
.Lbigger:
	lda A7			; |a| > |b|: a > b if positive
	jmpn .Lless
	jmpr .Lgreater
.Lbysign:
	lda A7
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
	lda c
	jpnz 1f
	lda #1			; __unorddf2: unordered
1:	ldc a
	ldbz
	cpa #$80
	jpnc 2f
	dec b			; -1
2:	rts
	.size __eqdf2, .-__eqdf2
	.size __nedf2, .-__nedf2
	.size __ltdf2, .-__ltdf2
	.size __ledf2, .-__ledf2
	.size __cmpdf2, .-__cmpdf2
	.size __gtdf2, .-__gtdf2
	.size __gedf2, .-__gedf2
	.size __unorddf2, .-__unorddf2

	.section .note.GNU-stack,"",@progbits
