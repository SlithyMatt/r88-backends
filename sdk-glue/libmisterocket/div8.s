; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused div8

	.include "sdk_all.inc"
	.section .text.div8,"ax",@progbits
	.globl div8
	.type div8, @function

div8:
	ldb #0
	exd                         ; DD = divisor
	ldb #0
	ldc a                       ; BC = dividend
	jsr div16
	lda c                       ; A = quotient
	exd                         ; C = remainder
	rts
