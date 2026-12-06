; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused text_dec8, text_dec16, text_dec16w

	.include "sdk_all.inc"
	.section .text.text_dec8,"ax",@progbits
	.globl text_dec8
	.type text_dec8, @function
	.globl text_dec16
	.type text_dec16, @function
	.globl text_dec16w
	.type text_dec16w, @function

; Decimal: divide by 10 until 0, pushing the digits, then print them
text_dec8:
	ldb #0
	ldc a
text_dec16:
	lda #0
text_dec16w:
	sta R5+1                    ; the width
	lda #0
	sta R5
_td_div:
	LDDD 10
	jsr div16
	exd
	lda c                       ; the remainder
	exd
	add #48
	pha
	lda R5
	inc a
	sta R5
	lda b
	ora c
	jpnz _td_div
_td_pad:
	lda R5                      ; digits >= width: no more spaces
	ldb R5+1
	cpa b
	jmpc _td_out
	lda #32
	jsr text_putc
	lda R5+1
	dec a
	sta R5+1
	jmpr _td_pad
_td_out:
	pla
	jsr text_putc
	lda R5
	dec a
	sta R5
	jpnz _td_out
	rts
