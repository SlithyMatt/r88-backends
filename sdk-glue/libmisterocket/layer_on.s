; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused layer_on, layer_off, sprites_on, sprites_off

	.include "sdk_all.inc"
	.section .text.layer_on,"ax",@progbits
	.globl sprites_on
	.type sprites_on, @function
	.globl layer_on
	.type layer_on, @function
	.globl sprites_off
	.type sprites_off, @function
	.globl layer_off
	.type layer_off, @function

sprites_on:
	lda #3
layer_on:
	jsr _bitmask
	ora VID_CTRL
	sta VID_CTRL
	rts
sprites_off:
	lda #3
layer_off:
	jsr _bitmask
	xnr #0
	and VID_CTRL
	sta VID_CTRL
	rts
