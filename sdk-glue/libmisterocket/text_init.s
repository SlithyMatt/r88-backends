; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused text_init

	.include "sdk_all.inc"
	.section .text.text_init,"ax",@progbits
	.globl text_init
	.type text_init, @function

text_init:
	; The font
	lda #TEXT_FONT >> 16
	LDBC TEXT_FONT&0xFFFF
	LDDD font8x8
	LDEE 96*8
	jsr vram_write
	jsr text_clear
	; The layer: 1 bpp tiles, 8x8
	SET8 _TEXT_REGS, LAYER_1BPP|_TEXT_MW|_TEXT_MH
	SET8 _TEXT_REGS+1, 0
	SET24 _TEXT_REGS+2, TEXT_MAP
	SET24 _TEXT_REGS+5, TEXT_FONT
	SET16 _TEXT_REGS+8, 0
	SET16 _TEXT_REGS+10, 0
	lda VID_CTRL
	ora #1 << TEXT_LAYER
	sta VID_CTRL
	; White for palette offset 15
	WINDOW_OPEN PAGE_VDP_TABLES
	lda #0xFF
	sta SDK_WINDOW + 0x400 + (4 * 241)
	sta SDK_WINDOW + 0x400 + (4 * 241) + 1
	sta SDK_WINDOW + 0x400 + (4 * 241) + 2
	WINDOW_CLOSE
	SET8 text_color, 15
	rts
