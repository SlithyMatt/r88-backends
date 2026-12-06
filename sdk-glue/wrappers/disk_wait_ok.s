; libmisterocket: disk_wait_ok, the C wrapper for disk_wait (see ok_from_carry.s)

	.include "sdk_all.inc"
	.section .text.disk_wait_ok,"ax",@progbits
	.globl disk_wait_ok
	.type disk_wait_ok, @function

; disk_wait_ok: wait for a command: true if it didn't fail
disk_wait_ok:
	jsr disk_wait
	jmp __sdk_ok_from_carry
