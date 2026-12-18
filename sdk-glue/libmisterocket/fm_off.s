; Generated from the MiSTeRocket SDK (misterocket cc2128a, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused fm_off

	.include "sdk_all.inc"
	.section .text.fm_off,"ax",@progbits
	.globl fm_off
	.type fm_off, @function

fm_off:
	ldc a
	lda #0x08
	jmp fm_write
