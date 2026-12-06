; libmisterocket: C wrappers for SDK routines that report in the carry flag
;
; C can't see the flags, so each wrapper calls the routine and turns the
; carry into a bool in A: 1 (true) when the carry is clear (success), 0
; when it is set. Arguments go in the same registers as for the routine
; itself, since the SDK's calling convention is the C ABI. Like every SDK
; routine, a wrapper keeps SP and R8-R15. See include/misterocket/sdk.h.

	.include "sdk_all.inc"
	.section .text.__sdk_ok_from_carry,"ax",@progbits
	.globl __sdk_ok_from_carry
	.type __sdk_ok_from_carry, @function

; __sdk_ok_from_carry: A = 1 if the carry is clear, 0 if it is set
__sdk_ok_from_carry:
	lda #0                      ; (LDA leaves the carry as it is)
	jpnc __sdk_ok_from_carry_1
	rts
__sdk_ok_from_carry_1:
	inc a
	rts
