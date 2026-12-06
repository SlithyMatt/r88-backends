; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused save_write

	.include "sdk_all.inc"
	.section .text.save_write,"ax",@progbits
	.globl save_write
	.type save_write, @function

save_write:
	exe
	STBC_M R1                   ; length
	exe
	STBC_M R5                   ; Save RAM offset
	exd                         ; BC = source
	jsr _phys                   ; DD = source page, BC = source offset
	STBC_M R0
	exd
	exe                         ; EE = source page
	exd
	LDBC_M R5                   ; DD = destination offset
	exd
	lda R5+1                    ; BC = destination page
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a
	ldc a
	ldb #PAGE_SAVE >> 8
	jmp phys_copy
