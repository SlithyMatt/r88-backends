; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused _dma_src_bc

	.include "sdk_all.inc"
	.section .text._dma_src_bc,"ax",@progbits
	.globl _dma_src_bc
	.type _dma_src_bc, @function

; _dma_src_bc / _dma_dst_bc: set the source or destination from the CPU
; address in BC
_dma_src_bc:
	jsr _phys
	stc DMA_SRC
	stb DMA_SRC+1
	exd
	stc DMA_SRC_PAGE
	stb DMA_SRC_PAGE+1
	exd
	rts
