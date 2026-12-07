; memcpy and memmove, which copies forward through it, hand-written: the pointers stay in BC and DD, which LDA/STA (BC)
; and (DD) and 16-bit INC/DEC walk, and a count in EE, four bytes a turn
; of the loop.
;
; Arguments go as in any call: the first in BC, the second in DD, the
; third in EE; the result in BC. A, BC, DD, EE, the flags and __r0-__r7
; are clobbered. picolibc leaves its own out (libc/machine/r88/meson.build),
; so every program gets this one; each string function is in its own file,
; so that a program can have its own of any other.

	.section .text.memcpy,"ax"
	.globl memcpy
	.type memcpy,@function
	.globl memmove
	.type memmove,@function
; void *memcpy(void *dst, const void *src, size_t n)
memcpy:
	phb			; dst, to return
	phc
	exe			; BC = n, EE = dst
	lda c
	and #3
	sta __r0		; the bytes past a multiple of 4
	lsr b
	ror c
	lsr b
	ror c
	exe			; BC = dst, EE = n / 4
	inc ee
	dec ee
	jmpz .Lrest
.Lquad:
	.rept 4
	lda (dd)
	sta (bc)
	inc dd
	inc bc
	.endr
	dec ee
	jpnz .Lquad
.Lrest:
	lda __r0
	jmpz .Ldone
	exe			; BC = 0 (EE was), EE = dst
	ldc a
	exe			; BC = dst, EE = the bytes left
.Lbyte:
	lda (dd)
	sta (bc)
	inc dd
	inc bc
	dec ee
	jpnz .Lbyte
.Ldone:
	plc
	plb
	rts

; void *memmove(void *dst, const void *src, size_t n): forward, as
; memcpy, unless dst is above src, which a forward copy could overwrite
; before reading; then from the end
memmove:
	exd			; BC = src, DD = dst
	stc __r1
	stb __r1+1
	exd
	lda c
	sub __r1
	lda b
	sbc __r1+1
	jmpc memcpy		; dst < src
	phb
	phc
	exe			; BC = n, EE = dst
	stc __r0
	stb __r0+1
	exe
	inc ee
	dec ee
	jmpz .Lmoved
	lda c			; dst += n
	add __r0
	ldc a
	lda b
	adc __r0+1
	ldb a
	exd			; src += n
	lda c
	add __r0
	ldc a
	lda b
	adc __r0+1
	ldb a
	exd
.Lback:
	dec bc
	dec dd
	lda (dd)
	sta (bc)
	dec ee
	jpnz .Lback
.Lmoved:
	plc
	plb
	rts
	.size memcpy, .-memcpy
	.size memmove, .-memmove

	.section .note.GNU-stack,"",@progbits
