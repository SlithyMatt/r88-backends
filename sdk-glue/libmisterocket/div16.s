; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused div16

	.include "sdk_all.inc"
	.section .text.div16,"ax",@progbits
	.globl div16
	.type div16, @function

; div16: restoring division. The dividend shifts out of R0 into the
; remainder in R1, and quotient bits shift into R0.
div16:
	stc R0
	stb R0+1
	exd
	stc R2                      ; divisor
	stb R2+1
	exd
	lda R2
	ora R2+1
	jpnz _d16_go
	sec
	rts
_d16_go:
	lda #0
	sta R1
	sta R1+1
	lda #16
	sta R3
_d16_loop:
	asl R0
	rol R0+1
	rol R1
	rol R1+1
	lda #0                      ; R4: the remainder overflowed 16 bits, so it
	adcz                        ; is certainly at least the divisor
	sta R4
	lda R1                      ; BC = remainder - divisor, carry = borrow
	sub R2
	ldc a
	lda R1+1
	sbc R2+1
	ldb a
	lda R4
	jpnz _d16_take
	jpnc _d16_take
	jmpr _d16_next
_d16_take:
	stc R1
	stb R1+1
	lda R0
	ora #1
	sta R0
_d16_next:
	lda R3
	dec a
	sta R3
	jpnz _d16_loop
	exd
	LDBC_M R1
	exd
	LDBC_M R0
	clc
	rts
