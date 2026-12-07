; strncmp, hand-written: the pointers stay in BC and DD, which LDA/STA (BC)
; and (DD) and 16-bit INC/DEC walk.
;
; Arguments go as in any call: the first in BC, the second in DD, the
; third in EE; the result in BC. A, BC, DD, EE, the flags and __r0-__r7
; are clobbered. picolibc leaves its own out (libc/machine/r88/meson.build),
; so every program gets this one; each string function is in its own file,
; so that a program can have its own of any other.

; The result of a comparison, from the flags of *a - *b at the first
; difference: -1 if a borrow, else 1
.macro result
	jpnc 1f
	ldb #$FF		; *a < *b
	ldc #$FF
	rts
1:	ldbz
	ldc #1
	rts
.endm

	.section .text.strncmp,"ax"
	.globl strncmp
	.type strncmp,@function
; int strncmp(const char *a, const char *b, size_t n)
strncmp:
	exd			; BC = b, DD = a
	inc ee
	dec ee
	jmpz .Lneq
1:	lda (dd)
	jmpz .Lnend		; the end of a: equal if b's too
	sub (bc)
	jpnz .Lndiff
	inc bc
	inc dd
	dec ee
	jpnz 1b
.Lneq:
	ldbz
	ldcz
	rts
.Lnend:
	sub (bc)		; 0 - *b
	jmpz .Lneq
.Lndiff:
	result
	.size strncmp, .-strncmp

	.section .note.GNU-stack,"",@progbits
