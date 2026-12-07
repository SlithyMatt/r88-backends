; Stack frame access for Clang's code (R88AsmPrinter): a call here is
; smaller than reaching a stack slot inline (LBCS, then adding the offset
; to BC through A). Each takes the slot's offset from the SP that LBCS
; reads in the caller, plus what is pushed here (2 for the return address,
; and the bytes each pushes, as noted), and may be at most 255 then.
;
; They keep to the registers and the stack, so code in an interrupt
; handler may use them too. They live in the main code bank
; (.text.fixed.*): through a far call's stub, the offsets would be off.
; A, BC and the flags are clobbered unless said otherwise.

	.section .text.fixed.__r88_frame,"ax"

; BC = SP (here) + A, the address of the slot
.macro slot
	lbcs
	add c
	ldc a
	jpnc 1f
	inc b
1:
.endm

; BC = the word in the slot at offset A - 2; A is its low byte
	.globl __r88_ldf
	.type __r88_ldf,@function
__r88_ldf:
	slot
	lda (bc)
	inc bc
	ldb (bc)
	ldc a
	rts
	.size __r88_ldf, .-__r88_ldf

; A = the byte in the slot at offset A - 2
	.globl __r88_ldf8
	.type __r88_ldf8,@function
__r88_ldf8:
	slot
	lda (bc)
	rts
	.size __r88_ldf8, .-__r88_ldf8

; The word in the slot at offset A - 4 = BC
	.globl __r88_stf
	.type __r88_stf,@function
__r88_stf:
	phb
	phc
	slot
	pla
	sta (bc)
	inc bc
	pla
	sta (bc)
	rts
	.size __r88_stf, .-__r88_stf

; The byte in the slot at offset C - 3 = A
	.globl __r88_stf8
	.type __r88_stf8,@function
__r88_stf8:
	pha
	lda c
	slot
	pla
	sta (bc)
	rts
	.size __r88_stf8, .-__r88_stf8

	.section .note.GNU-stack,"",@progbits
