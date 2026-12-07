; strchr, hand-written: the pointers stay in BC and DD, which LDA/STA (BC)
; and (DD) and 16-bit INC/DEC walk.
;
; Arguments go as in any call: the first in BC, the second in DD, the
; third in EE; the result in BC. A, BC, DD, EE, the flags and __r0-__r7
; are clobbered. picolibc leaves its own out (libc/machine/r88/meson.build),
; so every program gets this one; each string function is in its own file,
; so that a program can have its own of any other.

	.section .text.strchr,"ax"
	.globl strchr
	.type strchr,@function
; char *strchr(const char *s, int c): the first c in s (its 0 too), or NULL
strchr:
	exd			; C = c, DD = s
1:	lda (dd)
	cpa c
	jmpz .Lfound
	cpaz
	jmpz .Lnull		; the end, and no c
	inc dd
	jmpr 1b
.Lfound:
	exd			; BC = the pointer
	rts
.Lnull:
	ldbz
	ldcz
	rts
	.size strchr, .-strchr

	.section .note.GNU-stack,"",@progbits
