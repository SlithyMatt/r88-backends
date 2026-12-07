; memcmp, hand-written: the pointers stay in BC and DD, which LDA/STA (BC)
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

	.section .text.memcmp,"ax"
	.globl memcmp
	.type memcmp,@function
; int memcmp(const void *a, const void *b, size_t n)
memcmp:
	exd			; BC = b, DD = a
	inc ee
	dec ee
	jmpz .Lmeq
1:	lda (dd)
	sub (bc)
	jpnz .Lmdiff
	inc bc
	inc dd
	dec ee
	jpnz 1b
.Lmeq:
	ldbz
	ldcz
	rts
.Lmdiff:
	result
	.size memcmp, .-memcmp

	.section .note.GNU-stack,"",@progbits
