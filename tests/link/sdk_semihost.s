; Built with GNU as and ld against libmisterocket.a, then run on mremu with
; --semihost (tests/link/test_link.py): calls SDK routines from another
; object, waits for frame interrupts set up by _sdk_start, and prints "ok"
; through the semihosting port. Exits 0 when every result is right.
	.include "sdk_all.inc"

SEMI_PUTC = 0xFEF0
SEMI_EXIT = 0xFEF3

	.section .rodata.msg,"a"
ok_msg:	.asciz "ok\n"

	.section .text.main,"ax"
	.globl main
main:
	LDBC 1234
	LDDD 567
	jsr mul16		; BC:DD = 699678 = $000AAD1E
	lda c
	cpa #0x1E
	jpnz fail
	lda b
	cpa #0xAD
	jpnz fail
	exd
	lda c
	cpa #0x0A
	jpnz fail
	lda b
	cpa #0
	jpnz fail

	LDBC 50000
	LDDD 7
	jsr div16		; BC = 7142 = $1BE6, DD = 6
	lda c
	cpa #lo(7142)
	jpnz fail
	lda b
	cpa #hi(7142)
	jpnz fail
	exd
	lda c
	cpa #6
	jpnz fail

	lda #3
	jsr wait_frames		; needs the frame IRQ _sdk_start turned on

	LDBC ok_msg
print:	lda (bc)
	jmpz done
	sta SEMI_PUTC
	inc bc
	jmpr print
done:	lda #0
	sta SEMI_EXIT
	jmpr done

fail:	lda #1
	sta SEMI_EXIT
	jmpr fail
