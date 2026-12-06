; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused _spr_xy

	.include "sdk_all.inc"
	.section .text._spr_xy,"ax",@progbits
	.globl _spr_xy
	.type _spr_xy, @function

; _spr_xy: BC -> an entry; store DD, EE as X, Y and move BC past them
_spr_xy:
	exd
	stc R6
	stb R6+1
	exd
	lda R6
	sta (bc)
	inc bc
	lda R6+1
	sta (bc)
	inc bc
	exe
	stc R6
	stb R6+1
	exe
	lda R6
	sta (bc)
	inc bc
	lda R6+1
	sta (bc)
	inc bc
	rts
