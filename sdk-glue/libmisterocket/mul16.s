; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused mul16

	.include "sdk_all.inc"
	.section .text.mul16,"ax",@progbits
	.globl mul16
	.type mul16, @function

; mul16: the 32-bit product builds up in R2:R0, the multiplier shifting out
; of R0 as the product shifts in
mul16:
	stc R0
	stb R0+1
	exd
	stc R1                      ; multiplicand
	stb R1+1
	exd
	lda #0
	sta R2
	sta R2+1
	lda #16
	sta R3
_m16_loop:
	clc
	lda R0
	and #1
	jmpz _m16_shift
	lda R2                      ; high half += multiplicand, carry out in C
	add R1
	sta R2
	lda R2+1
	adc R1+1
	sta R2+1
_m16_shift:
	ror R2+1
	ror R2
	ror R0+1
	ror R0
	lda R3
	dec a
	sta R3
	jpnz _m16_loop
	exd
	LDBC_M R2
	exd
	LDBC_M R0
	rts
