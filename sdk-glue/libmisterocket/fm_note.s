; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused fm_note

	.include "sdk_all.inc"
	.section .text.fm_note,"ax",@progbits
	.globl fm_note
	.type fm_note, @function

fm_note:
	sta R6
	stc R7
	ldc a
	lda #0x08                    ; key off
	jsr fm_write
	lda R6
	add #0x28                    ; key code
	ldc R7
	jsr fm_write
	lda R6
	ora #0x78                    ; key on: all operators
	ldc a
	lda #0x08
	jmp fm_write
