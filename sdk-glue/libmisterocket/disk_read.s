; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused disk_read, disk_write

	.include "sdk_all.inc"
	.section .text.disk_read,"ax",@progbits
	.globl disk_write
	.type disk_write, @function
	.globl disk_read
	.type disk_read, @function

disk_write:
	pha
	lda #DISK_WRITE
	jmpr _disk_go
disk_read:
	pha
	lda #DISK_READ
_disk_go:
	sta R6
	jsr disk_wait
	stc DISK_LBA
	stb DISK_LBA+1
	exd
	stc DISK_LBA+2
	stb DISK_LBA+3
	exd
	exe
	stc DISK_BUF
	exe
	pla
	sta DISK_COUNT
	lda R6
	sta DISK_CMD
	jmp disk_wait
