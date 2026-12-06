; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused sdk_rand, rand_below

	.include "sdk_all.inc"
	.section .text.sdk_rand,"ax",@progbits
	.globl sdk_rand
	.type sdk_rand, @function
	.globl rand_below
	.type rand_below, @function

; sdk_rand: xorshift with shifts 7, 9 and 8 on the 16-bit seed. (Named so as
; not to clash with the C library's rand, which C programs may also use.)
sdk_rand:
	; x ^= x << 7
	lda seed
	lsr a
	ldc a                       ; C = low >> 1, carry = low bit 0
	lda #0
	ror a
	xor seed
	sta seed
	lda seed+1
	lsr a
	lda #0
	ror a
	ora c
	xor seed+1
	sta seed+1
	; x ^= x >> 9
	lsr a
	xor seed
	sta seed
	; x ^= x << 8
	xor seed+1
	sta seed+1
	ldb a
	ldc seed
	lda c
	rts

rand_below:
	pha
	jsr sdk_rand
	pla
	ldc a
	lda seed
	jsr mul8                    ; B = random * n / 256
	lda b
	rts
