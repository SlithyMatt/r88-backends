; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused vram_fill

	.include "sdk_all.inc"
	.section .text.vram_fill,"ax",@progbits
	.globl vram_fill
	.type vram_fill, @function

vram_fill:
	pha
	exd
	STBC_M R5                   ; length
	exd
	lda R5
	ora R5+1
	jpnz _vf_go
	pla
	rts
_vf_go:
	jsr dma_wait
	pla
	jsr _dma_dst_vram
	exe
	stc DMA_FILL
	exe
	SET16 R4, 1
	lda #DMA_FILL_MODE
	jmp _dma_tail
