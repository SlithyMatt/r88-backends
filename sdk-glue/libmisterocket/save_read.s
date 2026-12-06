; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused save_read

	.include "sdk_all.inc"
	.section .text.save_read,"ax",@progbits
	.globl save_read
	.type save_read, @function

save_read:
	exe
	STBC_M R1                   ; length
	exe
	exd
	STBC_M R0                   ; Save RAM offset (DMA keeps bits 12-0)
	exd
	lda R0+1                    ; source page: $8100 + offset / $2000
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a
	exe
	ldc a
	ldb #PAGE_SAVE >> 8
	exe
	jsr _phys                   ; DD = destination page, BC = offset
	exd
	jmp phys_copy
