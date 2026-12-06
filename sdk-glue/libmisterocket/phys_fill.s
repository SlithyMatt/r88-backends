; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused phys_fill

	.include "sdk_all.inc"
	.section .text.phys_fill,"ax",@progbits
	.globl phys_fill
	.type phys_fill, @function

phys_fill:
	pha
	jsr dma_wait
	pla
	sta DMA_FILL
	stc DMA_DST_PAGE
	stb DMA_DST_PAGE+1
	exd
	stc DMA_DST
	stb DMA_DST+1
	exd
	exe
	STBC_M R5
	exe
	lda R5
	ora R5+1
	jpnz _pf_go
	rts
_pf_go:
	SET16 R4, 1
	lda #DMA_FILL_MODE
	jmp _dma_tail
