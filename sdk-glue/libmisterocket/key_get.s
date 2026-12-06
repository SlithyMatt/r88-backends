; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused key_get

	.include "sdk_all.inc"
	.section .text.key_get,"ax",@progbits
	.globl key_get
	.type key_get, @function

key_get:
	lda _kbd_qn
	jpnz _kg_take
	rts
_kg_take:
	dec a
	sta _kbd_qn
	lda _kbd_qr
	add #_kbd_q & 0xFF
	ldc a
	lda #_kbd_q >> 8
	adcz
	ldb a
	lda _kbd_qr
	inc a
	and #7
	sta _kbd_qr
	lda (bc)
	rts
