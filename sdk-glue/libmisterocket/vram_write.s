; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused vram_write

	.include "sdk_all.inc"
	.section .text.vram_write,"ax",@progbits
	.globl vram_write
	.type vram_write, @function

vram_write:
	exe
	STBC_M R5                   ; length
	exe
	pha
	lda R5
	ora R5+1
	jpnz _vw_go
	pla
	rts
_vw_go:
	jsr dma_wait
	pla
	jsr _dma_dst_vram
	exd
	jsr _dma_src_bc
	SET16 R4, 1
	lda #0
	jmp _dma_tail
