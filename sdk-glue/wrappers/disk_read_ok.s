; libmisterocket: disk_read_ok, the C wrapper for disk_read (see ok_from_carry.s)

	.include "sdk_all.inc"
	.section .text.disk_read_ok,"ax",@progbits
	.globl disk_read_ok
	.type disk_read_ok, @function

; disk_read_ok: A = blocks, BC:DD = first block, EE = first buffer block: true if the read worked
disk_read_ok:
	jsr disk_read
	jmp __sdk_ok_from_carry
