; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused _dma_tail

	.include "sdk_all.inc"
	.section .text._dma_tail,"ax",@progbits
	.globl _dma_tail
	.type _dma_tail, @function

; _dma_tail: the source and destination are set; A = DMA_CTRL, R5 = length,
; R4 = the step for both. Run the transfer and wait for it.
_dma_tail:
	sta DMA_CTRL
	lda R5
	sta DMA_LEN
	lda R5+1
	sta DMA_LEN+1
	lda #0
	sta DMA_LEN+2
	lda R4
	sta DMA_SRC_STEP
	sta DMA_DST_STEP
	lda R4+1
	sta DMA_SRC_STEP+1
	sta DMA_DST_STEP+1
	lda #1
	sta DMA_START
_dt_wait:
	lda DMA_START
	jmpn _dt_wait
	rts
