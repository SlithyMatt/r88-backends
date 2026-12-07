; For Clang only (GCC has libgcc's): counting leading zeros, which Clang
; calls rather than doing it inline, under libgcc's names. The result is
; an int, in BC; for 0 (undefined in C) it is the width.
;
;   int __clzsi2(u32 a)   a in BC (bits 15-0) and DD
;   int __clzdi2(u64 a)   a in BC, DD, EE and __r0 (bits 63-48)
;
; The first byte from the top that isn't zero gives the count's multiple
; of 8, and its zero bits above its first 1 the rest. A, BC, DD, EE and
; the flags are clobbered.

	.section .text.__clzsi2,"ax"
	.globl __clzsi2
	.type __clzsi2,@function
__clzsi2:
	exd			; BC = bits 31-16
	lda b
	jpnz .L0
	lda c
	jpnz .L8
	exd			; BC = bits 15-0
	lda b
	jpnz .L16
	lda c
	jpnz .L24
	ldbz
	ldc #32
	rts
.L0:	ldcz
	jmpr .Lsbits
.L8:	ldc #8
	jmpr .Lsbits
.L16:	ldc #16
	jmpr .Lsbits
.L24:	ldc #24
.Lsbits:			; A, not zero: count its zeros above the 1
	ldbz
	cpaz
1:	jmpn 2f
	inc c
	asl a			; (sets S)
	jmpr 1b
2:	rts
	.size __clzsi2, .-__clzsi2

	.section .text.__clzdi2,"ax"
	.globl __clzdi2
	.type __clzdi2,@function
__clzdi2:
	lda __r0+1
	jpnz .Ld0
	lda __r0
	jpnz .Ld8
	exe			; BC = bits 47-32, EE = bits 15-0
	lda b
	jpnz .Ld16
	lda c
	jpnz .Ld24
	exd			; BC = bits 31-16
	lda b
	jpnz .Ld32
	lda c
	jpnz .Ld40
	exe			; BC = bits 15-0
	lda b
	jpnz .Ld48
	lda c
	jpnz .Ld56
	ldbz
	ldc #64
	rts
.Ld0:	ldcz
	jmpr .Ldbits
.Ld8:	ldc #8
	jmpr .Ldbits
.Ld16:	ldc #16
	jmpr .Ldbits
.Ld24:	ldc #24
	jmpr .Ldbits
.Ld32:	ldc #32
	jmpr .Ldbits
.Ld40:	ldc #40
	jmpr .Ldbits
.Ld48:	ldc #48
	jmpr .Ldbits
.Ld56:	ldc #56
.Ldbits:			; A, not zero: count its zeros above the 1
	ldbz
	cpaz
1:	jmpn 2f
	inc c
	asl a			; (sets S)
	jmpr 1b
2:	rts
	.size __clzdi2, .-__clzdi2

	.section .note.GNU-stack,"",@progbits
