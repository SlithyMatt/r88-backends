; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused irq_set

	.include "sdk_all.inc"
	.section .text.irq_set,"ax",@progbits
	.globl irq_set
	.type irq_set, @function

; ---------------------------------------------------------------------------
; irq_set: install an interrupt handler
;   A  = IRQ_STATUS bit number (IRQB_FRAME ... IRQB_DISK)
;   BC = handler, or 0 for none
; Enables the source in IRQ_ENABLE, or disables it for no handler (except the
; frame interrupt, which the SDK always keeps for counting frames).
; ---------------------------------------------------------------------------
irq_set:
	php
	sei
	stb R0+1
	stc R0
	pha
	asl a
	add #lo(irq_handlers)
	ldc a
	lda #hi(irq_handlers)
	adcz
	ldb a
	lda R0
	sta (bc)
	inc bc
	lda R0+1
	sta (bc)
	pla
	jsr _bitmask
	ldb a
	lda R0
	ora R0+1
	jmpz _is_off
	lda IRQ_ENABLE
	ora b
	jmpr _is_set
_is_off:
	inv b
	lda IRQ_ENABLE
	and b
	ora #IRQ_FRAME
_is_set:
	sta IRQ_ENABLE
	plp
	rts
