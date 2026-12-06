; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused phys_copy

	.include "sdk_all.inc"
	.section .text.phys_copy,"ax",@progbits
	.globl phys_copy
	.type phys_copy, @function

phys_copy:
	jsr dma_wait
	stc DMA_DST_PAGE
	stb DMA_DST_PAGE+1
	exd
	stc DMA_DST
	stb DMA_DST+1
	exd
	exe
	stc DMA_SRC_PAGE
	stb DMA_SRC_PAGE+1
	exe
	MOV16 DMA_SRC, R0
	MOV16 R5, R1
	lda R5
	ora R5+1
	jpnz _pc_go
	rts
_pc_go:
	SET16 R4, 1
	lda #0
	jmp _dma_tail
