; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused _layer_regs

	.include "sdk_all.inc"
	.section .text._layer_regs,"ax",@progbits
	.globl _layer_regs
	.type _layer_regs, @function

; _layer_regs: A = layer -> DD = the address of its registers
_layer_regs:
	asl a
	asl a
	asl a
	asl a
	add #L0_CTRL & 0xFF
	exd
	ldc a
	ldb #L0_CTRL >> 8
	exd
	rts
