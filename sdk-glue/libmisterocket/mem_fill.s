; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused mem_fill

	.include "sdk_all.inc"
	.section .text.mem_fill,"ax",@progbits
	.globl mem_fill
	.type mem_fill, @function

mem_fill:
	sta R4                      ; value, for now
	exd
	STBC_M R5                   ; length
	exd
	lda R5
	ora R5+1
	jpnz _mf_go
	rts
_mf_go:
	jsr dma_wait
	lda R4
	sta DMA_FILL
	jsr _dma_dst_bc
	SET16 R4, 1
	lda #DMA_FILL_MODE
	jmp _dma_tail
