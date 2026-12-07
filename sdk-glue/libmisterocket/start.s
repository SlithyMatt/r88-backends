; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.

	.include "sdk_all.inc"
	.section .text._sdk_start,"ax",@progbits
	.globl _sdk_start
	.type _sdk_start, @function
	.globl _sdk_irq
	.type _sdk_irq, @function
	.globl _sdk_nmi
	.type _sdk_nmi, @function

; ---------------------------------------------------------------------------
; Startup
; ---------------------------------------------------------------------------
_sdk_start:
	sei
	lds SDK_STACK
	; Clear SDK_RAM-$FFF9 with DMA channel 0 (at reset every slot shows its
	; own page, so a CPU address is also the physical address)
	SET16 DMA_DST, SDK_RAM&0x1FFF
	SET16 DMA_DST_PAGE, SDK_RAM>>13
	SET24 DMA_LEN, 0xFFFA-SDK_RAM
	SET8 DMA_FILL, 0
	SET8 DMA_CTRL, DMA_FILL_MODE
	SET8 DMA_START, 1
_ss_wait:
	lda DMA_START
	jmpn _ss_wait
	SET8 DMA_CTRL, 0

	SET16 VEC_IRQ, _sdk_irq
	SET16 VEC_NMI, _sdk_nmi
	lda RANDOM
	sta seed
	lda RANDOM
	ora #1                      ; never 0
	sta seed+1
	SET8 IRQ_ENABLE, IRQ_FRAME
	cli
	jsr main
_sdk_halt:
	hlt
	jmpr _sdk_halt

; ---------------------------------------------------------------------------
; Dispatchers
; ---------------------------------------------------------------------------
_sdk_irq:
	PUSHDD
	PUSHEE
.if SDK_IRQ_SAVE
	_PUSH_R0_R7
.endif
	lda IRQ_STATUS
	and IRQ_ENABLE
	sta _irq_bits
	; The frame: count it, then its handler
	and #IRQ_FRAME
	jmpz _si_frame_done
	sta IRQ_STATUS
	INC16 frames
	LDBC irq_handlers
	lda (bc)
	inc bc
	ora (bc)
	jmpz _si_frame_done
	dec bc
	jsr (bc)
_si_frame_done:
	lsr _irq_bits               ; the frame is done: the others, keyboard first
	jmpz _si_end                ; (often there are none)
	_IRQ_DISPATCH IRQB_KEYBOARD, 0
	_IRQ_DISPATCH IRQB_RASTER, 1
	_IRQ_DISPATCH IRQB_PCM, 0
	_IRQ_DISPATCH IRQB_FM, 0
	_IRQ_DISPATCH IRQB_DMA0, 1
	_IRQ_DISPATCH IRQB_DMA1, 1
	_IRQ_DISPATCH IRQB_DISK, 1
_si_end:
.if SDK_IRQ_SAVE
	_PULL_R7_R0
.endif
	PULLEE
	PULLDD
	rti

_sdk_nmi:
	PUSHDD
	PUSHEE
.if SDK_IRQ_SAVE
	_PUSH_R0_R7
.endif
	LDBC nmi_handler
	lda (bc)
	inc bc
	ora (bc)
	jmpz _sn_done
	dec bc
	jsr (bc)
_sn_done:
.if SDK_IRQ_SAVE
	_PULL_R7_R0
.endif
	PULLEE
	PULLDD
	rti
