; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused disk_wait

	.include "sdk_all.inc"
	.section .text.disk_wait,"ax",@progbits
	.globl disk_wait
	.type disk_wait, @function
; MiSTeRocket SDK: the data disk
;
;   disk_read   A = blocks (1-255), BC = first block in the file, bits 15-0,
;               DD = bits 31-16, EE = first buffer block (0-31): read blocks
;               into the disk buffer and wait. Carry set if it failed.
;   disk_write  the same, writing the buffer's blocks to the file
;   disk_wait   wait for a command to finish. Carry set if it failed.
;
; The buffer is 16 KB at pages $8300-$8301 (PAGE_DISK): block n is at offset
; n * 512. Read DISK_STATUS for whether a file is mounted (DISK_MOUNTED) and
; read-only (DISK_READONLY), and DISK_SIZE for its size in blocks.

disk_wait:
	lda DISK_CMD
	jmpn disk_wait
	and #DISK_ERROR
	jmpz _dw_ok
	sec
	rts
_dw_ok:
	clc
	rts
