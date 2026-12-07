; Saving and restoring the callee-saved pseudo-registers __r8-__r15, for
; runtime routines that need more room than the caller-saved __r0-__r7
; (64-bit multiply and divide, and double). The routine calls
; __r88_save_hi first thing, and ends by jumping to __r88_return_hi,
; which returns to its caller. They are in the main code bank
; (.text.fixed.*), where a call or jump from any bank reaches.

	.section .text.fixed.__r88_hisave,"ax"

; Push __r8-__r15 under the return address. Keeps BC, DD, EE and
; __r0-__r6 (the arguments); clobbers A and __r7.
	.globl __r88_save_hi
	.type __r88_save_hi,@function
__r88_save_hi:
	pla
	sta __r7
	pla
	sta __r7+1
	.irp r, __r8, __r8+1, __r9, __r9+1, __r10, __r10+1, __r11, __r11+1, __r12, __r12+1, __r13, __r13+1, __r14, __r14+1, __r15, __r15+1
	lda \r
	pha
	.endr
	lda __r7+1
	pha
	lda __r7
	pha
	rts
	.size __r88_save_hi, .-__r88_save_hi

; Restore __r8-__r15 and return (from the routine that called
; __r88_save_hi). Keeps BC, DD, EE and __r0-__r7: the result.
	.globl __r88_return_hi
	.type __r88_return_hi,@function
__r88_return_hi:
	.irp r, __r15+1, __r15, __r14+1, __r14, __r13+1, __r13, __r12+1, __r12, __r11+1, __r11, __r10+1, __r10, __r9+1, __r9, __r8+1, __r8
	pla
	sta \r
	.endr
	rts
	.size __r88_return_hi, .-__r88_return_hi

	.section .note.GNU-stack,"",@progbits
