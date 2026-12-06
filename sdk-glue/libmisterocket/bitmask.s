; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused _bitmask

	.include "sdk_all.inc"
	.section .text._bitmask,"ax",@progbits
	.globl _bitmask
	.type _bitmask, @function

; _bitmask: A = 1 << A (A = 0-7). Uses C.
_bitmask:
	ldc a
	lda #1
	jmpr _bm_test
_bm_shift:
	asl a
_bm_test:
	dec c
	jmpp _bm_shift
	rts
