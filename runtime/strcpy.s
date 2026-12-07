; strcpy, hand-written: the pointers stay in BC and DD, which LDA/STA (BC)
; and (DD) and 16-bit INC/DEC walk.
;
; Arguments go as in any call: the first in BC, the second in DD, the
; third in EE; the result in BC. A, BC, DD, EE, the flags and __r0-__r7
; are clobbered. picolibc leaves its own out (libc/machine/r88/meson.build),
; so every program gets this one; each string function is in its own file,
; so that a program can have its own of any other.

	.section .text.strcpy,"ax"
	.globl strcpy
	.type strcpy,@function
; char *strcpy(char *dst, const char *src)
strcpy:
	phb			; dst, to return
	phc
	dec bc
	dec dd
1:	inc bc
	inc dd
	lda (dd)
	sta (bc)		; (keeps Z)
	jpnz 1b
	plc
	plb
	rts
	.size strcpy, .-strcpy

	.section .note.GNU-stack,"",@progbits
