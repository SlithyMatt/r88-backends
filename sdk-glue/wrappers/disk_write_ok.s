; libmisterocket: disk_write_ok, the C wrapper for disk_write (see ok_from_carry.s)

	.include "sdk_all.inc"
	.section .text.disk_write_ok,"ax",@progbits
	.globl disk_write_ok
	.type disk_write_ok, @function

; disk_write_ok: the same, writing: true if the write worked
disk_write_ok:
	jsr disk_write
	jmp __sdk_ok_from_carry
