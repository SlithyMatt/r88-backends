; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused _pal_ptr

	.include "sdk_all.inc"
	.section .text._pal_ptr,"ax",@progbits
	.globl _pal_ptr
	.type _pal_ptr, @function

; _pal_ptr: A = index -> BC = the entry in the window (with $8200 mapped)
_pal_ptr:
	ldc a
	ldb #0
	asl c
	rol b
	asl c
	rol b
	lda b
	ora #(SDK_WINDOW + 0x400) >> 8
	ldb a
	rts
