; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused _spr_ptr

	.include "sdk_all.inc"
	.section .text._spr_ptr,"ax",@progbits
	.globl _spr_ptr
	.type _spr_ptr, @function

; _spr_ptr: BC = sprite -> BC = its entry in the window (with $8201 mapped)
_spr_ptr:
	asl c
	rol b
	asl c
	rol b
	asl c
	rol b
	lda b
	and #0x0F
	ora #SDK_WINDOW >> 8
	ldb a
	rts
