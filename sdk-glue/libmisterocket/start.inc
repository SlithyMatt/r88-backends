; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; MiSTeRocket SDK: startup, interrupts and frames
;
; _sdk_start runs first (sdk.inc jumps to it from $0000). It:
;   - sets the stack pointer to SDK_STACK
;   - clears RAM from SDK_RAM to $FFF9 (the program's variables, the stack and
;     the SDK workspace), by DMA
;   - points the IRQ and NMI vectors at the SDK's dispatchers
;   - seeds sdk_rand from RANDOM
;   - enables the frame interrupt and interrupts (CLI)
;   - calls main; if main returns, the CPU waits (HLT) forever
;
; The IRQ dispatcher saves DD, EE and (with SDK_IRQ_SAVE) R0-R7, then for
; each enabled source that is set, in bit order: acknowledges it if it is a
; source that's cleared by writing IRQ_STATUS (frame, raster, DMA, disk) and
; calls its handler from irq_handlers. The frame interrupt also counts frames.
; The keyboard, PCM and FM sources stay set until their handler clears them
; at the source (by reading KBD_DATA, writing PCM_END, or the YM2151's
; register $14). Handlers end with RTS, and may change any register.

; ---------------------------------------------------------------------------
; Save and restore R0-R7 on the stack
; ---------------------------------------------------------------------------
.macro _PUSH_R0_R7
	lda R0
	pha
	lda R0+1
	pha
	lda R1
	pha
	lda R1+1
	pha
	lda R2
	pha
	lda R2+1
	pha
	lda R3
	pha
	lda R3+1
	pha
	lda R4
	pha
	lda R4+1
	pha
	lda R5
	pha
	lda R5+1
	pha
	lda R6
	pha
	lda R6+1
	pha
	lda R7
	pha
	lda R7+1
	pha
.endm

.macro _PULL_R7_R0
	pla
	sta R7+1
	pla
	sta R7
	pla
	sta R6+1
	pla
	sta R6
	pla
	sta R5+1
	pla
	sta R5
	pla
	sta R4+1
	pla
	sta R4
	pla
	sta R3+1
	pla
	sta R3
	pla
	sta R2+1
	pla
	sta R2
	pla
	sta R1+1
	pla
	sta R1
	pla
	sta R0+1
	pla
	sta R0
.endm

; Call the handler for IRQ_STATUS bit `bit`, if the source is being handled
; and has a handler; `ack` 1 writes the bit to IRQ_STATUS first. _irq_bits
; holds the sources still to look at, shifted so that this one is in bit 0.
.macro _IRQ_DISPATCH bit, ack
	lsr _irq_bits
	jpnc .Lskip\@
.if \ack
	lda #1 << (\bit)
	sta IRQ_STATUS
.endif
	ldb #hi(irq_handlers + (2 * (\bit)))
	ldc #lo(irq_handlers + (2 * (\bit)))
	lda (bc)
	inc bc
	ora (bc)
	jmpz .Lskip\@
	dec bc
	jsr (bc)
.Lskip\@:
.endm
