; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused nmi_stop

	.include "sdk_all.inc"
	.section .text.nmi_stop,"ax",@progbits
	.globl nmi_stop
	.type nmi_stop, @function

nmi_stop:
	lda #0
	sta NMI_CTRL
	rts
