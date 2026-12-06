; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused layer_set

	.include "sdk_all.inc"
	.section .text.layer_set,"ax",@progbits
	.globl layer_set
	.type layer_set, @function

layer_set:
	jsr _layer_regs
	lda #15
	sta R6
_ls_loop:
	lda (bc)
	sta (dd)
	inc bc
	inc dd
	lda R6
	dec a
	sta R6
	jpnz _ls_loop
	rts
