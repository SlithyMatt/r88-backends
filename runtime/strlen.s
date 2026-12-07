; strlen, hand-written: the pointers stay in BC and DD, which LDA/STA (BC)
; and (DD) and 16-bit INC/DEC walk.
;
; Arguments go as in any call: the first in BC, the second in DD, the
; third in EE; the result in BC. A, BC, DD, EE, the flags and __r0-__r7
; are clobbered. picolibc leaves its own out (libc/machine/r88/meson.build),
; so every program gets this one; each string function is in its own file,
; so that a program can have its own of any other.

	.section .text.strlen,"ax"
	.globl strlen
	.type strlen,@function
; size_t strlen(const char *s)
strlen:
	stc __r0
	stb __r0+1
	dec bc
1:	inc bc
	lda (bc)
	jpnz 1b
	lda c			; the end - s
	sub __r0
	ldc a
	lda b
	sbc __r0+1
	ldb a
	rts
	.size strlen, .-strlen

	.section .note.GNU-stack,"",@progbits
