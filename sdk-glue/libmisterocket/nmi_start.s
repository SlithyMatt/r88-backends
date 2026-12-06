; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused nmi_start

	.include "sdk_all.inc"
	.section .text.nmi_start,"ax",@progbits
	.globl nmi_start
	.type nmi_start, @function

; ---------------------------------------------------------------------------
; nmi_start: call a handler at a fixed interval, from the NMI timer
;   BC = handler
;   DD = the interval in microseconds, bits 15-0
;   A  = the interval, bits 23-16
; nmi_stop: stop it
; ---------------------------------------------------------------------------
nmi_start:
	stb nmi_handler+1
	stc nmi_handler
	sta NMI_PERIOD+2
	exd
	stc NMI_PERIOD
	stb NMI_PERIOD+1
	exd
	lda #0
	sta NMI_CTRL
	lda #1
	sta NMI_CTRL
	rts
