; memset, hand-written: the pointers stay in BC and DD, which LDA/STA (BC)
; and (DD) and 16-bit INC/DEC walk, and a count in EE, four bytes a turn
; of the loop.
;
; Arguments go as in any call: the first in BC, the second in DD, the
; third in EE; the result in BC. A, BC, DD, EE, the flags and __r0-__r7
; are clobbered. picolibc leaves its own out (libc/machine/r88/meson.build),
; so every program gets this one; each string function is in its own file,
; so that a program can have its own of any other.

	.section .text.memset,"ax"
	.globl memset
	.type memset,@function
; void *memset(void *dst, int c, size_t n)
memset:
	phb			; dst, to return
	phc
	exd			; BC = c, DD = dst
	stc __r1		; the byte
	exe			; BC = n
	lda c
	and #3
	sta __r0		; the bytes past a multiple of 4
	lsr b
	ror c
	lsr b
	ror c
	exe			; EE = n / 4
	lda __r1
	inc ee
	dec ee
	jmpz .Lsrest
.Lsquad:
	.rept 4
	sta (dd)
	inc dd
	.endr
	dec ee
	jpnz .Lsquad
.Lsrest:
	ldc __r0
	jmpz .Lsdone
.Lsbyte:
	sta (dd)
	inc dd
	dec c
	jpnz .Lsbyte
.Lsdone:
	plc
	plb
	rts
	.size memset, .-memset

	.section .note.GNU-stack,"",@progbits
