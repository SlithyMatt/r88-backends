; strcmp, hand-written: the pointers stay in BC and DD, which LDA/STA (BC)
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

	.section .text.strcmp,"ax"
	.globl strcmp
	.type strcmp,@function
; int strcmp(const char *a, const char *b), as unsigned chars
strcmp:
	exd			; BC = b, DD = a
1:	lda (dd)
	jmpz .Lend		; the end of a: equal if b's too
	sub (bc)
	jpnz .Ldiff
	inc bc
	inc dd
	jmpr 1b
.Lend:
	sub (bc)		; 0 - *b
	jpnz .Ldiff
	ldbz
	ldcz
	rts
.Ldiff:
	result
	.size strcmp, .-strcmp

	.section .note.GNU-stack,"",@progbits
