; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused save_format

	.include "sdk_all.inc"
	.section .text.save_format,"ax",@progbits
	.globl save_format
	.type save_format, @function

save_format:
	PUSHBC
	LDBC PAGE_SAVE
	LDDD 0
	lda #0
	LDEE 0x8000
	jsr phys_fill
	PULLBC
	exd                         ; DD -> the signature
	LDBC 0                      ; at Save RAM offset 0
	LDEE 4
	jmp save_write
