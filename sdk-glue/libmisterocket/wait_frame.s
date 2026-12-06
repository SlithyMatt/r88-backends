; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused wait_frame, wait_frames

	.include "sdk_all.inc"
	.section .text.wait_frame,"ax",@progbits
	.globl wait_frames
	.type wait_frames, @function
	.globl wait_frame
	.type wait_frame, @function

; ---------------------------------------------------------------------------
; wait_frame: wait for the next frame interrupt (the start of vertical blank)
; wait_frames: wait for A frames (A = 0 returns at once)
; Interrupts must be enabled.
; ---------------------------------------------------------------------------
wait_frames:
	ldb a
_wfs_loop:
	cpbz
	jmpz _wf_done
	PUSHBC
	jsr wait_frame
	PULLBC
	dec b
	jmpr _wfs_loop
wait_frame:
	lda frames
_wf_loop:
	hlt
	ldb frames
	cpa b
	jmpz _wf_loop
_wf_done:
	rts
