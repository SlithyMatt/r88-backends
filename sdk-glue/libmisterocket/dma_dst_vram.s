; Generated from the MiSTeRocket SDK (misterocket cc2128a, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused _dma_dst_vram

	.include "sdk_all.inc"
	.section .text._dma_dst_vram,"ax",@progbits
	.globl _dma_dst_vram
	.type _dma_dst_vram, @function

; _dma_dst_vram: A = VRAM address bits 17-16, BC = bits 15-0 -> the destination
_dma_dst_vram:
	stc DMA_DST
	stb DMA_DST+1               ; (DMA keeps offset bits 12-0)
	asl a
	asl a
	asl a
	and #0x18
	stc R6
	ldc a
	lda b
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a
	ora c                       ; page $8000 + address bits 17-13
	sta DMA_DST_PAGE
	lda #0x80
	sta DMA_DST_PAGE+1
	ldc R6
	rts
