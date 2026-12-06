; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused _phys

	.include "sdk_all.inc"
	.section .text._phys,"ax",@progbits
	.globl _phys
	.type _phys, @function

; _phys: BC = CPU address -> DD = its page, BC = the offset in the page
_phys:
	stc R7
	lda b
	and #0x1F
	sta R7+1                    ; R7 = offset
	lda b
	lsr a
	lsr a
	lsr a
	lsr a
	and #0x0E
	ldc a
	ldb #MMU_SLOT0 >> 8         ; BC -> the slot's MMU register
	lda (bc)
	sta R6
	inc bc
	lda (bc)
	ldb a
	ldc R6
	exd                         ; DD = page
	LDBC_M R7
	rts
