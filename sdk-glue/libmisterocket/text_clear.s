; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused text_clear

	.include "sdk_all.inc"
	.section .text.text_clear,"ax",@progbits
	.globl text_clear
	.type text_clear, @function

text_clear:
	lda #TEXT_MAP >> 16
	LDBC TEXT_MAP&0xFFFF
	LDDD _TEXT_SIZE
	LDEE 0
	jsr vram_fill
	lda #0
	sta text_col
	sta text_row
	rts
