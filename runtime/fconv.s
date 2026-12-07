; float conversions and negation, for both compilers, with libgcc's names.
; (libgcc leaves its own out: config/r88/t-r88.)
;
;   __negsf2                  -a
;   __floatsisf, __floatunsisf, __floatdisf, __floatundisf
;                             long, unsigned long, long long and unsigned
;                             long long to float, rounding to nearest even
;   __fixsfsi, __fixunssfsi, __fixsfdi, __fixunssfdi
;                             float to those, toward zero. Out of range,
;                             the result is the type's limit on that side
;                             (NaN by its sign bit), and unsigned of a
;                             negative is 0, as compiler-rt's.
;   __extendsfdf2             float to double, exactly
;   __truncdfsf2              double to float, rounding to nearest even
;
; Arguments and results go as in any call: 32 bits in BC (bits 15-0) and
; DD (31-16), 64 bits in BC, DD, EE and __r0 (63-48). A, BC, DD, EE, the
; flags and __r0-__r7 are clobbered. Rounding and packing are fpack.s's.

; The integer or double being converted, low byte first; then the
; mantissa for fpack.s, in the first four
X0 = __r1
X1 = __r1+1
X2 = __r2
X3 = __r2+1
X4 = __r3
X5 = __r3+1
X6 = __r4
X7 = __r4+1
EA = __r0		; the float's biased exponent
SA = __r5		; the sign, bit 7, for fpack.s
E = __r6		; an exponent, 16 bits, signed

; Store the 32-bit argument at X0-X3
.macro store32
	stc X0
	stb X1
	exd
	stc X2
	stb X3
.endm

; The 64-bit argument at X0-X7
.macro store64
	lda __r0
	sta X6
	lda __r0+1
	sta X7
	store32
	exe
	stc X4
	stb X5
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

; X0-X(N-1) = 0 - itself
.macro negate n
	ldaz
	sub X0
	sta X0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	ldaz
	sbc X\k
	sta X\k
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

; The float exponent of the float at X0-X3, into A
.macro exponent
	lda X2
	asl a			; C = the exponent's low bit
	lda X3
	rol a			; the sign goes out
.endm

; ----------------------------------------------------------------------

	.section .text.__negsf2,"ax"
	.globl __negsf2
	.type __negsf2,@function
__negsf2:
	exd
	lda b
	xor #$80
	ldb a
	exd
	rts
	.size __negsf2, .-__negsf2

; ----------------------------------------------------------------------
; Integers to float: all go to 64 bits, then the top 32 below the leading
; 1 (with the rest as sticky) are rounded

	.section .text.__floatdisf,"ax"
	.globl __floatsisf
	.type __floatsisf,@function
__floatsisf:
	store32
	lda X3			; sign-extend
	cpa #$80
	ldaz
	sbcz			; 0 or $FF
	jmpr .Lsi
	.globl __floatunsisf
	.type __floatunsisf,@function
__floatunsisf:
	store32
	ldaz
.Lsi:
	sta X4
	sta X5
	sta X6
	sta X7
	jmpr .Lsigned
	.globl __floatundisf
	.type __floatundisf,@function
__floatundisf:
	store64
	ldaz
	jmpr .Lsign
	.globl __floatdisf
	.type __floatdisf,@function
__floatdisf:
	store64
.Lsigned:
	lda X7
	and #$80
.Lsign:
	sta SA
	jmpz .Lmagnitude
	negate 8
.Lmagnitude:
	lda X7
	ora X6
	ora X5
	ora X4
	ora X3
	ora X2
	ora X1
	ora X0
	jpnz .Lnonzero
	sta SA			; +0
	jmp __r88_sf_zero
.Lnonzero:
	lda #127 + 63		; X = 1.xxx * 2^63
	sta EA
.Lbytes:
	lda X7			; shift up by bytes while the top one is 0
	jpnz .Lbits
	.irp k, 7, 6, 5, 4, 3, 2, 1
	lda X\k - 1
	sta X\k
	.endr
	ldaz
	sta X0
	lda EA
	sub #8
	sta EA
	jmpr .Lbytes
.Lbits:
	lda X7			; then by bits until the top bit is set
	jmpn .Lnormal
	asl X0
	.irp k, 1, 2, 3, 4, 5, 6, 7
	rol X\k
	.endr
	lda EA
	dec a
	sta EA
	jmpr .Lbits
.Lnormal:
	lda X0			; the low half is sticky
	ora X1
	ora X2
	ora X3
	ldb a
	lda X4
	sta X0
	lda X5
	sta X1
	lda X6
	sta X2
	lda X7
	sta X3
	lda b
	jmpz 1f
	lda X0
	ora #1
	sta X0
1:	jmp __r88_sf_round	; fpack.s: round, pack and return
	.size __floatsisf, .-__floatsisf
	.size __floatunsisf, .-__floatunsisf
	.size __floatundisf, .-__floatundisf
	.size __floatdisf, .-__floatdisf

; ----------------------------------------------------------------------
; Float to integers of N bytes: the 24-bit mantissa goes to the top of
; X0-X(N-1), which shifts right until it's the integer, toward zero

; Shift X0-X(N-1) right by C, dropping what goes out
.macro shift_right n
1:	cpc #8
	jpnc 2f
	.irp k, 0, 1, 2, 3, 4, 5, 6
	.if \k < \n - 1
	lda X\k + 1
	sta X\k
	.endif
	.endr
	ldaz
	sta \n - 1 + X0
	lda c
	sub #8
	ldc a
	jmpr 1b
2:	cpcz
	jmpz 4f
3:	lsr \n - 1 + X0
	.irp k, 6, 5, 4, 3, 2, 1, 0
	.if \k < \n - 1
	ror X\k
	.endif
	.endr
	dec c
	jpnz 3b
4:
.endm

; The conversion; SIGNED 1 or 0. Out of range goes to .Lmax/.Lmin, local
; to each use.
.macro fix n, signed
	store32
	lda X3
	and #$80
	sta SA
	exponent
	cpa #127
	jmpc .Lone\@
	jmp .Lzero\@		; below 1 (zero and subnormals too)
.Lone\@:
	sub #127
	ldb a			; the integer has B + 1 bits
	.if \signed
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
	; X = the mantissa, at the top: X(N-1) X(N-2) X(N-3)
	lda X2
	ora #$80
	ldc a
	lda X1
	sta \n - 2 + X0
	lda X0
	sta \n - 3 + X0
	lda c
	sta \n - 1 + X0
	.irp k, 0, 1, 2, 3, 4
	.if \k < \n - 3
	ldaz
	sta X\k
	.endif
	.endr
	; Shift right by 8N - 1 - B
	lda #8 * \n - 1
	sub b
	ldc a
	shift_right \n
	.if \signed
	lda SA
	jmpz .Lret\@
	negate \n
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

	.section .text.__fixsfsi,"ax"
	.globl __fixsfsi
	.type __fixsfsi,@function
__fixsfsi:
	fix 4, 1
	.size __fixsfsi, .-__fixsfsi

	.section .text.__fixunssfsi,"ax"
	.globl __fixunssfsi
	.type __fixunssfsi,@function
__fixunssfsi:
	fix 4, 0
	.size __fixunssfsi, .-__fixunssfsi

	.section .text.__fixsfdi,"ax"
	.globl __fixsfdi
	.type __fixsfdi,@function
__fixsfdi:
	fix 8, 1
	.size __fixsfdi, .-__fixsfdi

	.section .text.__fixunssfdi,"ax"
	.globl __fixunssfdi
	.type __fixunssfdi,@function
__fixunssfdi:
	fix 8, 0
	.size __fixunssfdi, .-__fixunssfdi

; ----------------------------------------------------------------------
; double to float: the top 32 bits of the double's 53-bit mantissa, with
; the rest as sticky, at the float's exponent: fpack.s takes it from there

	.section .text.__truncdfsf2,"ax"
	.globl __truncdfsf2
	.type __truncdfsf2,@function
__truncdfsf2:
	store64
	lda X7
	and #$80
	sta SA
	; The exponent, 11 bits: E+1 = X7 bits 6-4; E = X7 bits 3-0, X6 bits 7-4
	lda X7
	and #$7F
	ldb a
	lsr a
	lsr a
	lsr a
	lsr a
	sta E+1
	lda b
	asl a
	asl a
	asl a
	asl a
	ldb a
	lda X6
	lsr a
	lsr a
	lsr a
	lsr a
	ora b
	sta E
	; 2047: infinity or NaN; 0: zero or subnormal, far below a float's
	cpa #$FF
	jpnz 1f
	lda E+1
	cpa #7
	jpnz 1f
	lda X6
	and #$0F
	ora X5
	ora X4
	ora X3
	ora X2
	ora X1
	ora X0
	jmpz .Ltinf
	jmp __r88_sf_nan
.Ltinf:
	jmp __r88_sf_inf
1:	lda E
	ora E+1
	jpnz 2f
	jmp __r88_sf_zero
2:	lda E			; E -= 1023 - 127
	sub #$80
	sta E
	lda E+1
	sbc #3
	sta E+1
	; The mantissa, 53 bits from X6 bit 4 (the hidden bit), shifted up
	; 3 so that its top is X6 bit 7
	lda X6
	and #$0F
	ora #$10
	sta X6
	ldc #3
3:	asl X0
	rol X1
	rol X2
	rol X3
	rol X4
	rol X5
	rol X6
	dec c
	jpnz 3b
	lda X0			; X2-X0 are sticky
	ora X1
	ora X2
	ldb a
	lda X3
	sta X0
	lda X4
	sta X1
	lda X5
	sta X2
	lda X6
	sta X3
	lda b
	jmpz 4f
	lda X0
	ora #1
	sta X0
4:	jmp __r88_sf_finish	; fpack.s: the exponent's range, round, pack
	.size __truncdfsf2, .-__truncdfsf2

; ----------------------------------------------------------------------
; float to double: exact. The mantissa's 23 bits go to the top of the
; double's 52, and the exponent is rebiased.

	.section .text.__extendsfdf2,"ax"
	.globl __extendsfdf2
	.type __extendsfdf2,@function
__extendsfdf2:
	store32
	lda X3
	and #$80
	sta SA
	exponent
	sta E
	ldaz
	sta E+1
	lda E
	cpa #$FF
	jpnz .Lxfinite
	lda X2			; infinity or NaN
	and #$7F
	ora X1
	ora X0
	jmpz 1f
	ldb #$7F		; NaN: $7FF8000000000000
	ldc #$F8
	jmp .Lxtop
1:	lda #$7F		; infinity: sign | $7FF0000000000000
	ora SA
	ldb a
	ldc #$F0
	jmp .Lxtop
.Lxfinite:
	lda X2
	and #$7F
	sta X2
	lda E
	jpnz .Lxnormal
	lda X2			; zero, or subnormal
	ora X1
	ora X0
	jpnz .Lxsubnormal
	ldb SA			; zero: the sign alone
	ldcz
	jmp .Lxtop
.Lxsubnormal:
	lda #1			; 1, less a step for each shift until normal
	sta E
1:	lda X2
	jmpn 2f			; the hidden bit's place
	asl X0
	rol X1
	rol X2
	lda E
	sub #1
	sta E
	lda E+1
	sbcz
	sta E+1
	jmpr 1b
2:	lda X2
	and #$7F
	sta X2
.Lxnormal:
	lda E			; E += 1023 - 127
	add #$80
	sta E
	lda E+1
	adc #3
	sta E+1
	; The mantissa >> 3 for the top, its low 3 bits at the top of X3
	ldaz
	sta X3
	ldc #3
1:	lsr X2
	ror X1
	ror X0
	ror X3
	dec c
	jpnz 1b
	; The top bytes: sign | E >> 4, and E << 4 | the mantissa's top 4
	lda E
	asl a
	asl a
	asl a
	asl a
	ora X2
	ldc a
	lda E+1
	ldb a
	lda E
	lsr b			; E >> 4, in A (E < 2048: 7 bits)
	ror a
	lsr b
	ror a
	lsr b
	ror a
	lsr b
	ror a
	ora SA
	ldb a
	; BC = bits 63-48, then the rest
	stc __r0
	stb __r0+1
	ldb X1
	ldc X0
	exe
	ldb X3
	ldcz
	exd
	ldbz
	ldcz
	rts
.Lxtop:
	stc __r0		; B, C: bits 63-48; the rest 0
	stb __r0+1
	ldbz
	ldcz
	exe
	ldbz
	ldcz
	exd
	ldbz
	ldcz
	rts
	.size __extendsfdf2, .-__extendsfdf2

	.section .note.GNU-stack,"",@progbits
