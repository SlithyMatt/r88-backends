; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused _dma_dst_bc

	.include "sdk_all.inc"
	.section .text._dma_dst_bc,"ax",@progbits
	.globl _dma_dst_bc
	.type _dma_dst_bc, @function

_dma_dst_bc:
	jsr _phys
	stc DMA_DST
	stb DMA_DST+1
	exd
	stc DMA_DST_PAGE
	stb DMA_DST_PAGE+1
	exd
	rts
