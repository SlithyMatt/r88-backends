; libmisterocket: save_check_ok, the C wrapper for save_check (see ok_from_carry.s)

	.include "sdk_all.inc"
	.section .text.save_check_ok,"ax",@progbits
	.globl save_check_ok
	.type save_check_ok, @function

; save_check_ok: BC -> 4 bytes: true if Save RAM starts with them
save_check_ok:
	jsr save_check
	jmp __sdk_ok_from_carry
