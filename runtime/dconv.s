; double conversions and negation, for both compilers, with libgcc's
; names. (libgcc leaves its own out: config/r88/t-r88.) float to double
; and back are fconv.s's.
;
;   __negdf2                  -a
;   __floatsidf, __floatunsidf, __floatdidf, __floatundidf
;                             long, unsigned long, long long and unsigned
;                             long long to double (the 64-bit ones
;                             rounding to nearest even)
;   __fixdfsi, __fixunsdfsi, __fixdfdi, __fixunsdfdi
;                             double to those, toward zero. Out of range,
;                             the result is the type's limit on that side
;                             (NaN by its sign bit), and unsigned of a
;                             negative is 0, as compiler-rt's.
;
; Arguments and results go as in any call: 32 bits in BC (bits 15-0) and
; DD (31-16), 64 bits in BC, DD, EE and __r0 (63-48). A, BC, DD, EE, the
; flags and __r0-__r7 are clobbered. Rounding and packing are dpack.s's,
; which saves and restores __r8-__r15 for the integers to double.

; The double being converted, low byte first, then the integer
X0 = __r1
X1 = __r1+1
X2 = __r2
X3 = __r2+1
X4 = __r3
X5 = __r3+1
X6 = __r4
X7 = __r4+1
; The integer being converted, then the mantissa, for dpack.s
W0 = __r8
W1 = __r8+1
W2 = __r9
W3 = __r9+1
W4 = __r10
W5 = __r10+1
W6 = __r11
W7 = __r11+1
E = __r0		; the double's exponent, 16 bits, for dpack.s
SA = __r5		; the sign, bit 7, for dpack.s
T = __r5+1
EX = __r6		; the double's exponent, 16 bits, to integers

; Store the 32-bit argument at P0-P3
.macro store32 p
	stc \p\()0
	stb \p\()1
	exd
	stc \p\()2
	stb \p\()3
.endm

; The 64-bit argument at P0-P7
.macro store64 p
	lda __r0
	sta \p\()6
	lda __r0+1
	sta \p\()7
	store32 \p
	exe
	stc \p\()4
	stb \p\()5
.endm

; Return X0-X3, or X0-X7
.macro ret32
	ldb X3
	ldc X2
	exd
	ldb X1
	ldc X0
	rts
.endm
.macro ret64
	lda X6
	sta __r0
	lda X7
	sta __r0+1
	ldb X5
	ldc X4
	exe
	ret32
.endm

; P0-P(N-1) = 0 - itself
.macro negate p, n
	ldaz
	sub \p\()0
	sta \p\()0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	ldaz
	sbc \p\()\k
	sta \p\()\k
	.endif
	.endr
.endm

; Every byte of X0-X(N-1) = A
.macro fill n
	.irp k, 0, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	sta X\k
	.endif
	.endr
.endm

; ----------------------------------------------------------------------

	.section .text.__negdf2,"ax"
	.globl __negdf2
	.type __negdf2,@function
__negdf2:
	lda __r0+1
	xor #$80
	sta __r0+1
	rts
	.size __negdf2, .-__negdf2

; ----------------------------------------------------------------------
; Integers to double: all go to 64 bits, which shift up until the top bit
; is set, then right 3 for dpack.s, with what goes out as sticky

	.section .text.__floatdidf,"ax"
	.globl __floatsidf
	.type __floatsidf,@function
__floatsidf:
	jsr __r88_df_save
	store32 W
	lda W3			; sign-extend
	cpa #$80
	ldaz
	sbcz			; 0 or $FF
	jmpr .Lsi
	.globl __floatunsidf
	.type __floatunsidf,@function
__floatunsidf:
	jsr __r88_df_save
	store32 W
	ldaz
.Lsi:
	sta W4
	sta W5
	sta W6
	sta W7
	jmpr .Lsigned
	.globl __floatundidf
	.type __floatundidf,@function
__floatundidf:
	jsr __r88_df_save
	store64 W
	ldaz
	jmpr .Lsign
	.globl __floatdidf
	.type __floatdidf,@function
__floatdidf:
	jsr __r88_df_save
	store64 W
.Lsigned:
	lda W7
	and #$80
.Lsign:
	sta SA
	jmpz .Lmagnitude
	negate W, 8
.Lmagnitude:
	lda W7
	.irp k, 6, 5, 4, 3, 2, 1, 0
	ora W\k
	.endr
	jpnz .Lnonzero
	sta SA			; +0
	jmp __r88_df_zero
.Lnonzero:
	lda #$3E			; W = 1.xxx * 2^63: 1023 + 63 = $43E
	sta E
	lda #$04
	sta E+1
.Lbytes:
	lda W7			; shift up by bytes while the top one is 0
	jpnz .Lbits
	.irp k, 7, 6, 5, 4, 3, 2, 1
	lda W\k - 1
	sta W\k
	.endr
	ldaz
	sta W0
	lda E
	sub #8
	sta E
	lda E+1
	sbcz
	sta E+1
	jmpr .Lbytes
.Lbits:
	lda W7			; then by bits until the top bit is set
	jmpn .Lnormal
	asl W0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	rol W\k
	.endr
	lda E
	sub #1
	sta E
	lda E+1
	sbcz
	sta E+1
	jmpr .Lbits
.Lnormal:
	lda W0			; the 3 bits that go out are sticky
	and #$07
	sta T
	.rept 3
	lsr W7
	.irp k, 6, 5, 4, 3, 2, 1, 0
	ror W\k
	.endr
	.endr
	lda T
	jmpz 1f
	lda W0
	ora #1
	sta W0
1:	jmp __r88_df_round	; dpack.s: round, pack and return
	.size __floatsidf, .-__floatsidf
	.size __floatunsidf, .-__floatunsidf
	.size __floatundidf, .-__floatundidf
	.size __floatdidf, .-__floatdidf

; ----------------------------------------------------------------------
; Double to integers of N bytes: the 53-bit mantissa goes to the top of
; X0-X7, which shifts right until it's the integer, toward zero

; Shift X0-X7 right by C, dropping what goes out
.macro shift_right
1:	cpc #8
	jpnc 2f
	.irp k, 0, 1, 2, 3, 4, 5, 6
	lda X\k + 1
	sta X\k
	.endr
	ldaz
	sta X7
	lda c
	sub #8
	ldc a
	jmpr 1b
2:	cpcz
	jmpz 4f
3:	lsr X7
	.irp k, 6, 5, 4, 3, 2, 1, 0
	ror X\k
	.endr
	dec c
	jpnz 3b
4:
.endm

; The conversion; SIGNED 1 or 0. Out of range goes to .Lmax/.Lmin, local
; to each use.
.macro fix n, signed
	store64 X
	lda X7
	and #$80
	sta SA
	; The exponent, less 1023: below 0 (zero and subnormals too) is 0
	lda X6
	sta EX
	lda X7
	and #$7F
	sta EX+1
	.rept 4
	lsr EX+1
	ror EX
	.endr
	lda EX
	sub #$FF		; 1023 = $3FF
	ldb a			; the integer has B + 1 bits
	lda EX+1
	sbc #$03
	jpnc .Lone\@
	jmp .Lzero\@
.Lone\@:
	jmpz .Lfits\@		; below 256
	.if \signed
	lda SA			; too big: the limit on its side
	jmpn .Lmin\@
	.endif
	jmp .Lmax\@
.Lfits\@:
	.if \signed
	lda b
	cpa #8 * \n - 1
	jpnc 1f
	lda SA			; too big: the limit on its side
	jmpn .Lmin\@
	jmp .Lmax\@
1:
	.else
	lda SA
	jmpn .Lzero\@		; negative: 0
	lda b
	cpa #8 * \n
	jpnc 1f
	jmp .Lmax\@
1:
	.endif
	; X = the mantissa, at the top: the hidden bit at bit 63
	lda X6
	and #$0F
	ora #$10
	sta X7
	.irp k, 6, 5, 4, 3, 2, 1
	lda X\k - 1
	sta X\k
	.endr
	ldaz
	sta X0
	.rept 3
	asl X0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	rol X\k
	.endr
	.endr
	; Shift right by 63 - B
	lda #63
	sub b
	ldc a
	shift_right
	.if \signed
	lda SA
	jmpz .Lret\@
	negate X, \n
	.endif
	jmp .Lret\@
.Lzero\@:
	ldaz
	fill \n
	jmp .Lret\@
.Lmax\@:
	lda #$FF
	fill \n
	.if \signed
	lda #$7F
	sta \n - 1 + X0
	.endif
	jmp .Lret\@
.Lmin\@:
	ldaz
	fill \n
	lda #$80
	sta \n - 1 + X0
.Lret\@:
	.if \n == 4
	ret32
	.else
	ret64
	.endif
.endm

	.section .text.__fixdfsi,"ax"
	.globl __fixdfsi
	.type __fixdfsi,@function
__fixdfsi:
	fix 4, 1
	.size __fixdfsi, .-__fixdfsi

	.section .text.__fixunsdfsi,"ax"
	.globl __fixunsdfsi
	.type __fixunsdfsi,@function
__fixunsdfsi:
	fix 4, 0
	.size __fixunsdfsi, .-__fixunsdfsi

	.section .text.__fixdfdi,"ax"
	.globl __fixdfdi
	.type __fixdfdi,@function
__fixdfdi:
	fix 8, 1
	.size __fixdfdi, .-__fixdfdi

	.section .text.__fixunsdfdi,"ax"
	.globl __fixunsdfdi
	.type __fixunsdfdi,@function
__fixunsdfdi:
	fix 8, 0
	.size __fixunsdfdi, .-__fixunsdfdi

	.section .note.GNU-stack,"",@progbits
