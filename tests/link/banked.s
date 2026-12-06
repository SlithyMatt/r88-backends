; Banked code, built with GNU as and ld (tests/link/banked.ld) and run on
; mremu with --semihost by tests/link/test_link.py. Calls into two code
; banks through the stubs ld makes: with arguments and results in every
; register and the carry, from one bank into another, through function
; pointers, and from an NMI that keeps interrupting the stubs. Exits 0 if
; every result is right, else with the number of the check that failed.
	.include "sdk_all.inc"

SEMI_PUTC = 0xFEF0
SEMI_EXIT = 0xFEF3

; Compare A with VALUE; exit with CODE if they differ
.macro CHECK value, code
	cpa #\value
	jmpz .Lok\@
	lda #\code
	jmp fail
.Lok\@:
.endm

	.section .bss.vars,"aw",@nobits
nmi_count:	.skip 2
fnptr:		.skip 2
loops:		.skip 2

	.section .rodata.table,"a"
table:	.2byte b9_inc_a		; a banked function's address: its stub

	.section .text.main,"ax"
	.globl main
	.type main, @function
main:
	lda #0
	sta nmi_count
	sta nmi_count+1
	LDBC on_nmi
	LDDD 97
	lda #0
	jsr nmi_start		; an NMI every 97 us, calling into bank 8
	lda #lo(3000)
	sta loops
	lda #hi(3000)
	sta loops+1
round:
	; Arguments in A, BC and DD; results in A, BC, DD and the carry
	lda #0x11
	LDBC 0x1234
	LDDD 0x5678
	clc
	jsr b8_mix		; A + 1, BC and DD swapped, carry set
	jmpc .Lcarry
	lda #1
	jmp fail
.Lcarry:
	CHECK 0x12, 2
	lda c
	CHECK 0x78, 3
	lda b
	CHECK 0x56, 4
	exd
	lda c
	CHECK 0x34, 5
	lda b
	CHECK 0x12, 6

	; Bank 8 calls bank 9, then itself, and is mapped again in between
	LDBC 100
	jsr b8_outer		; BC = 100 * 2 + 1
	lda c
	CHECK 201, 7
	lda b
	CHECK 0, 8

	; Through a function pointer in a table
	lda #41
	LDBC table
	jsr (bc)
	CHECK 42, 9

	; Through a pointer made with lo() and hi()
	lda #lo(b9_inc_a)
	sta fnptr
	lda #hi(b9_inc_a)
	sta fnptr+1
	lda #99
	LDBC fnptr
	jsr (bc)
	CHECK 100, 10

	lda loops
	sub #1
	sta loops
	lda loops+1
	sbcz
	sta loops+1
	ora loops
	jmpz .Ldone
	jmp round
.Ldone:
	jsr nmi_stop
	lda nmi_count+1		; the NMI ran hundreds of times
	cpa #0
	jmpz .Lfew
	LDBC ok_msg
.Lprint:
	lda (bc)
	jmpz .Lexit
	sta SEMI_PUTC
	inc bc
	jmpr .Lprint
.Lexit:
	lda #0
	jmp fail
.Lfew:
	lda #11
fail:
	sta SEMI_EXIT
	jmpr fail

	.type on_nmi, @function
on_nmi:
	jsr b8_count
	rts

	.section .rodata.msg,"a"
ok_msg:	.asciz "ok\n"

; ---- Bank 8
	.section .text.bank8.mix,"ax"
	.type b8_mix, @function
b8_mix:
	add #1
	exd
	sec
	rts

	.section .text.bank8.outer,"ax"
	.type b8_outer, @function
b8_outer:
	jsr b9_double		; into bank 9: a stub
	jsr b8_inc_bc		; in this bank: a plain call
	rts

	.section .text.bank8.inc,"ax"
	.type b8_inc_bc, @function
b8_inc_bc:
	inc bc
	rts

	.section .text.bank8.count,"ax"
	.type b8_count, @function
b8_count:
	lda nmi_count
	add #1
	sta nmi_count
	lda nmi_count+1
	adcz
	sta nmi_count+1
	rts

; ---- Bank 9
	.section .text.bank9.double,"ax"
	.type b9_double, @function
b9_double:
	asl c
	rol b
	rts

	.section .text.bank9.inc,"ax"
	.type b9_inc_a, @function
b9_inc_a:
	inc a
	rts
