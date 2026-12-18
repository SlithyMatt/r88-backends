; Generated from the MiSTeRocket SDK (misterocket cc2128a, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused dma_wait

	.include "sdk_all.inc"
	.section .text.dma_wait,"ax",@progbits
	.globl dma_wait
	.type dma_wait, @function
; MiSTeRocket SDK: memory copies and fills, by DMA
;
;   mem_copy    BC = destination, DD = source, EE = length: copy bytes between
;               CPU addresses. Overlapping blocks are copied correctly.
;   mem_fill    BC = destination, A = value, DD = length
;   vram_write  A = VRAM address bits 17-16, BC = VRAM address bits 15-0,
;               DD = source (CPU address), EE = length
;   vram_fill   A = VRAM address bits 17-16, BC = VRAM address bits 15-0,
;               DD = length, EE = value (low byte)
;   phys_copy   BC = destination page, DD = destination offset,
;               EE = source page, R0 = source offset, R1 = length
;   phys_fill   BC = destination page, DD = destination offset, A = value,
;               EE = length
;   dma_wait    wait for DMA channel 0 to finish
;
; All of them use DMA channel 0 and wait for it to finish, before starting and
; after. A length of 0 does nothing. CPU addresses are turned into pages
; through the MMU, so a block may cross from one slot into the next only if
; the two slots show consecutive pages (as they do at reset). DMA channel 1 is
; left for the program.
;
; They use R4-R7 as scratch.

dma_wait:
	lda DMA_START
	jmpn dma_wait
	rts
