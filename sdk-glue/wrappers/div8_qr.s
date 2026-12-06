; libmisterocket: div8_qr, a C wrapper for div8
;
; div8 leaves the quotient in A and the remainder in C, which is not where
; C looks for a result. div8_qr returns them as a div8_t { quot, rem }: a
; 2-byte struct comes back like a 16-bit integer, in BC, with the first
; byte (quot) in C and the second (rem) in B. With a divisor of 0, div8
; sets the carry and leaves quot = the dividend and rem = 0, and so does
; div8_qr. (div16 needs no wrapper: its results, BC and DD, are already
; where a 4-byte struct is returned.)

	.include "sdk_all.inc"
	.section .text.div8_qr,"ax",@progbits
	.globl div8_qr
	.type div8_qr, @function

; div8_qr: A / C -> C = quotient, B = remainder
div8_qr:
	jsr div8
	ldb c
	ldc a
	rts
