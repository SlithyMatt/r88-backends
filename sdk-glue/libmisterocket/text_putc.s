; Generated from the MiSTeRocket SDK (misterocket cc2128a, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused text_putc

	.include "sdk_all.inc"
	.section .text.text_putc,"ax",@progbits
	.globl text_putc
	.type text_putc, @function

text_putc:
	cpa #10
	jpnz _tp_char
_tp_newline:
	lda #0
	sta text_col
	lda text_row
	inc a
	cpa #TEXT_ROWS
	jpnc _tp_row
	lda #0
_tp_row:
	sta text_row
	rts
_tp_char:
	sub #0x20
	jmpc _tp_bad                ; below $20
	cpa #0x7F - 0x20
	jpnc _tp_good               ; $20-$7E
_tp_bad:
	lda #63 - 0x20
_tp_good:
	sta R7                      ; the tile
	; BC = row * bytes per map row + column * 2
	lda text_row
	ldc a
	ldb #0
	lda #_TEXT_SHIFT
	sta R6
_tp_shift:
	asl c
	rol b
	lda R6
	dec a
	sta R6
	jpnz _tp_shift
	lda text_col
	asl a
	add c
	ldc a
	lda b
	adcz
	ldb a
	; + TEXT_MAP: A = address bits 17-16, BC = bits 15-0
	lda c
	add #TEXT_MAP & 0xFF
	ldc a
	lda b
	adc #(TEXT_MAP >> 8) & 0xFF
	ldb a
	lda #0
	adc #TEXT_MAP >> 16
	; DD = the VRAM page, BC = the entry in the window
	asl a
	asl a
	asl a
	sta R6
	lda b
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a
	ora R6
	exd
	ldc a
	ldb #0x80
	exd
	lda b
	and #0x1F
	ora #SDK_WINDOW >> 8
	ldb a
	WINDOW_OPEN_DD
	lda R7
	sta (bc)
	inc bc
	lda text_color
	asl a
	asl a
	asl a
	asl a
	sta (bc)
	WINDOW_CLOSE
	; Next column
	lda text_col
	inc a
	sta text_col
	cpa #TEXT_COLS
	jmpc _tp_newline
	rts
