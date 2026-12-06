; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused spr_hide_all

	.include "sdk_all.inc"
	.section .text.spr_hide_all,"ax",@progbits
	.globl spr_hide_all
	.type spr_hide_all, @function

spr_hide_all:
	LDBC PAGE_SPRITES
	LDDD 0
	lda #0
	LDEE 512*8
	jmp phys_fill
