; Integer multiply, divide and remainder, for both compilers, under their
; libgcc names: __mulhi3, __mulsi3, __muldi3 (16, 32 and 64 bits), and
; __udivXi3, __umodXi3, __divXi3, __modXi3 for X = h, s, d. The Rocket88
; has no instruction for them.
;
; Arguments and results go as in any call: 16 bits in BC; 32 in BC (bits
; 15-0) and DD; 64 in BC, DD, EE and __r0 (63-48). The second operand
; follows the first: in DD, in EE and __r0, or in __r1-__r4. A, BC, DD,
; EE, the flags and __r0-__r7 are clobbered; the 64-bit routines save and
; restore __r8-__r15 (hisave.s), for room.
;
; Multiplication is shift and add, the smaller operand the multiplier, to
; stop as soon as what is left of it is 0. Division is shift and subtract,
; one bit of quotient a step, after skipping the dividend's leading zero
; bytes. Signed division rounds toward 0, and the remainder has the
; dividend's sign. Division by 0 gives all ones, and the remainder the
; dividend.

; P0-P(N-1) = BASE, BASE+1, ...: the bytes of an operand, low first
.macro bytes p, base, n
	.irp k, 0, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	\p\()\k = \base + \k
	.endif
	.endr
.endm

; X = 0
.macro zero x, n
	ldaz
	.irp k, 0, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	sta \x\()\k
	.endif
	.endr
.endm

; X = Y
.macro copy x, y, n
	.irp k, 0, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	lda \y\()\k
	sta \x\()\k
	.endif
	.endr
.endm

; X += Y
.macro addto x, y, n
	lda \x\()0
	add \y\()0
	sta \x\()0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	lda \x\()\k
	adc \y\()\k
	sta \x\()\k
	.endif
	.endr
.endm

; X -= Y
.macro subfrom x, y, n
	lda \x\()0
	sub \y\()0
	sta \x\()0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	lda \x\()\k
	sbc \y\()\k
	sta \x\()\k
	.endif
	.endr
.endm

; C: X < Y (a borrow from X - Y)
.macro below x, y, n
	lda \x\()0
	sub \y\()0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	lda \x\()\k
	sbc \y\()\k
	.endif
	.endr
.endm

; X <<= 1; C = the bit that goes out
.macro shl x, n
	asl \x\()0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	rol \x\()\k
	.endif
	.endr
.endm

; X = X << 1 | C; C = the bit that goes out
.macro rotl x, n
	.irp k, 0, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	rol \x\()\k
	.endif
	.endr
.endm

; X >>= 1; C = the bit that goes out
.macro shr x, n
	lsr \n - 1 + \x\()0
	.irp k, 6, 5, 4, 3, 2, 1, 0
	.if \k < \n - 1
	ror \x\()\k
	.endif
	.endr
.endm

; Z: X is 0
.macro is_zero x, n
	lda \x\()0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	ora \x\()\k
	.endif
	.endr
.endm

; X = -X if X < 0
.macro abs x, n
	lda \n - 1 + \x\()0
	asl a			; C = the sign
	jpnc 1f
	ldaz
	sub \x\()0
	sta \x\()0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	ldaz
	sbc \x\()\k
	sta \x\()\k
	.endif
	.endr
1:
.endm

; Swap X and Y
.macro swap x, y, n
	.irp k, 0, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	lda \x\()\k
	ldb \y\()\k
	sta \y\()\k
	stb \x\()\k
	.endif
	.endr
.endm

; Store the arguments: N bytes each, at X and Y
.macro args x, y, n
	stc \x\()0
	stb \x\()1
	.if \n == 2
	exd
	stc \y\()0
	stb \y\()1
	.elseif \n == 4
	exd
	stc \x\()2
	stb \x\()3
	exe
	stc \y\()0
	stb \y\()1
	lda __r0
	sta \y\()2
	lda __r0+1
	sta \y\()3
	.else			; 8: Y is already __r1-__r4
	exd
	stc \x\()2
	stb \x\()3
	exe
	stc \x\()4
	stb \x\()5
	lda __r0
	sta \x\()6
	lda __r0+1
	sta \x\()7
	.endif
.endm

; Return X, N bytes
.macro return x, n
	.if \n == 8
	lda \x\()6
	sta __r0
	lda \x\()7
	sta __r0+1
	ldb \x\()5
	ldc \x\()4
	exe
	.endif
	.if \n >= 4
	ldb \x\()3
	ldc \x\()2
	exd
	.endif
	ldb \x\()1
	ldc \x\()0
	.if \n == 8
	jmp __r88_return_hi
	.else
	rts
	.endif
.endm

; ----------------------------------------------------------------------
; R = A * B, N bytes: for each bit of B, from the bottom, add A to R if
; it's set, then double A

.macro mul n, a, b, r
	.if \n == 8
	jsr __r88_save_hi
	.endif
	args \a, \b, \n
	.if \n == 2
	; Byte-sized operands avoid 16-bit multiplier work on each iteration.
	lda \a\()1
	ora \b\()1
	jpnz .Lmul_full\@
	lda \a\()0
	sub \b\()0
	jpnc 1f
	lda \a\()0
	ldb \b\()0
	sta \b\()0
	stb \a\()0
1:	lda \a\()0
	sub #16
	jpnc .Lmul_byte_loop\@
	lda \b\()0
	sub #16
	jpnc .Lmul_byte_loop\@
	zero \r, \n
.Lmul_nibble_loop\@:
	lsr \b\()0
	jpnc .Lmul_nibble_shift\@
	lda \r\()0
	add \a\()0
	sta \r\()0
.Lmul_nibble_shift\@:
	asl \a\()0
	lda \b\()0
	jmpz .Lmul_nibble_done\@
	jmp .Lmul_nibble_loop\@
.Lmul_nibble_done\@:
	return \r, \n
.Lmul_byte_loop\@:
	zero \r, \n
2:	lsr \b\()0
	jpnc 3f
	lda \r\()0
	add \a\()0
	sta \r\()0
	lda \r\()1
	adc \a\()1
	sta \r\()1
3:	asl \a\()0
	rol \a\()1
	lda \b\()0
	jmpz 4f
	jmp 2b
4:	return \r, \n
.Lmul_full\@:
	.endif
	; the smaller one the multiplier, B
	below \a, \b, \n
	jpnc 1f
	swap \a, \b, \n
1:	zero \r, \n
2:	shr \b, \n
	jpnc 3f
	addto \r, \a, \n
3:	shl \a, \n
	is_zero \b, \n
	jmpz 4f
	jmp 2b
4:	return \r, \n
.endm

	.section .text.__mulhi3,"ax"
	.globl __mulhi3
	.type __mulhi3,@function
__mulhi3:
	bytes HA, __r0, 2
	bytes HB, __r1, 2
	bytes HR, __r2, 2
	mul 2, HA, HB, HR
	.size __mulhi3, .-__mulhi3

	.section .text.__mulsi3,"ax"
	.globl __mulsi3
	.type __mulsi3,@function
__mulsi3:
	bytes SA, __r1, 4
	bytes SB, __r3, 4
	bytes SR, __r5, 4
	mul 4, SA, SB, SR
	.size __mulsi3, .-__mulsi3

	.section .text.__muldi3,"ax"
	.globl __muldi3
	.type __muldi3,@function
__muldi3:
	bytes DA, __r8, 8
	bytes DB, __r1, 8
	bytes DR, __r12, 8
	mul 8, DA, DB, DR
	.size __muldi3, .-__muldi3

; ----------------------------------------------------------------------
; Division, N bytes: Q (the dividend, then the quotient) / D, with the
; remainder in R. SEL is 1 for the remainder, 0 for the quotient; NEG's
; bit 7, to negate it. Each width's four routines share it; their
; symbols take H, S or D in front, for 16, 32 and 64 bits.

.macro divmod n, name, q, d, r, sel, neg
	.globl __udiv\name
	.type __udiv\name,@function
	.globl __umod\name
	.type __umod\name,@function
	.globl __div\name
	.type __div\name,@function
	.globl __mod\name
	.type __mod\name,@function
__udiv\name:
	ldaz
	jmpr .Lunsigned\@
__umod\name:
	lda #1
.Lunsigned\@:
	sta \sel		; (kept by __r88_save_hi)
	.if \n == 8
	jsr __r88_save_hi
	.endif
	args \q, \d, \n
	ldaz
	sta \neg
	jmp .Ldivide\@
__div\name:
	ldaz
	jmpr .Lsigned\@
__mod\name:
	lda #1
.Lsigned\@:
	sta \sel
	.if \n == 8
	jsr __r88_save_hi
	.endif
	args \q, \d, \n
	lda \n - 1 + \q\()0	; the quotient's sign: the operands' differ
	xor \n - 1 + \d\()0
	ldc a
	lda \sel
	jmpz 1f
	lda \n - 1 + \q\()0	; the remainder's: the dividend's
	ldc a
1:	stc \neg
	abs \q, \n
	abs \d, \n

.Ldivide\@:
	is_zero \d, \n
	jpnz 1f
	copy \r, \q, \n		; by 0: all ones, and the dividend left
	lda #$FF
	.irp k, 0, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	sta \q\()\k
	.endif
	.endr
	jmp .Lresult\@
1:	zero \r, \n
	ldc #8 * \n
	; Leading zero bytes of the dividend: zero bytes of the quotient
.Lbytes\@:
	lda \n - 1 + \q\()0
	jpnz .Ldispatch\@
	.irp k, 7, 6, 5, 4, 3, 2, 1
	.if \k < \n
	lda \q\()\k - 1
	sta \q\()\k
	.endif
	.endr
	ldaz
	sta \q\()0
	lda c
	sub #8
	ldc a
	jpnz .Lbytes\@
	jmp .Lresult\@		; the dividend is 0
.Ldispatch\@:
.if \n == 2
	; A byte divisor needs only a 9-bit transient remainder.
	lda \d\()1
	jpnz .Lbit\@
	jmp .Lbitbyte\@
.endif
	; Then a bit at a time: R:Q <<= 1, and if R >= D, R -= D and the
	; quotient's bit is 1. R never shifts past N bytes: it is below D,
	; and while D is 2^(8N-1) or more, nothing has been taken from it, so
	; it is the dividend's top bits, fewer than 8N - 1 of them.
.Lbit\@:
	shl \q, \n
	rotl \r, \n
	below \r, \d, \n
	jmpc .Lnext\@
	subfrom \r, \d, \n
	lda \q\()0
	ora #1
	sta \q\()0
.Lnext\@:
	dec c
	jmpz .Lresult\@
	jmp .Lbit\@
.if \n == 2
.Lbitbyte\@:
	shl \q, \n
	rotl \r, \n
	lda \r\()1
	jpnz .Lsubtractbyte\@
	lda \r\()0
	sub \d\()0
	jmpc .Lnextbyte\@
	sta \r\()0
	jmp .Lsetbitbyte\@
.Lsubtractbyte\@:
	lda \r\()0
	sub \d\()0
	sta \r\()0
	lda \r\()1
	sbc \d\()1
	sta \r\()1
.Lsetbitbyte\@:
	lda \q\()0
	ora #1
	sta \q\()0
.Lnextbyte\@:
	dec c
	jmpz .Lresult\@
	jmp .Lbitbyte\@
.endif

.Lresult\@:
	lda \sel
	jmpz 1f
	copy \q, \r, \n
1:	lda \neg
	asl a
	jpnc 2f
	ldaz
	sub \q\()0
	sta \q\()0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	ldaz
	sbc \q\()\k
	sta \q\()\k
	.endif
	.endr
2:	return \q, \n
	.size __udiv\name, .-__udiv\name
	.size __umod\name, .-__umod\name
	.size __div\name, .-__div\name
	.size __mod\name, .-__mod\name
.endm

	.section .text.__divmodhi,"ax"
	bytes HQ, __r0, 2
	bytes HD, __r1, 2
	bytes HR, __r2, 2
	HSEL = __r3
	HNEG = __r3+1
	divmod 2, hi3, HQ, HD, HR, HSEL, HNEG

	.section .text.__divmodsi,"ax"
	bytes SQ, __r1, 4
	bytes SD, __r3, 4
	bytes SR, __r5, 4
	SSEL = __r7
	SNEG = __r7+1
	divmod 4, si3, SQ, SD, SR, SSEL, SNEG

	.section .text.__divmoddi,"ax"
	bytes DQ, __r8, 8
	bytes DD, __r1, 8
	bytes DR, __r12, 8
	DSEL = __r5
	DNEG = __r5+1
	divmod 8, di3, DQ, DD, DR, DSEL, DNEG

	.section .note.GNU-stack,"",@progbits
