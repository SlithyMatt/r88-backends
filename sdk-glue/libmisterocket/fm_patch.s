; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused fm_patch

	.include "sdk_all.inc"
	.section .text.fm_patch,"ax",@progbits
	.globl fm_patch
	.type fm_patch, @function

fm_patch:
	sta R6                      ; the channel
	exd                         ; DD -> the patch
_fp_loop:
	lda (dd)
	jmpz _fp_done
	add R6
	sta R7
	inc dd
	lda (dd)
	ldc a
	inc dd
	lda R7
	jsr fm_write
	jmpr _fp_loop
_fp_done:
	rts
