; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused input_update

	.include "sdk_all.inc"
	.section .text.input_update,"ax",@progbits
	.globl input_update
	.type input_update, @function

input_update:
	_JOY_BYTE JOY0_L, 0
	_JOY_BYTE JOY0_H, 1
	_JOY_BYTE JOY0_L+4, 2
	_JOY_BYTE JOY0_H+4, 3
	_JOY_BYTE JOY0_L+8, 4
	_JOY_BYTE JOY0_H+8, 5
	_JOY_BYTE JOY0_L+12, 6
	_JOY_BYTE JOY0_H+12, 7
	_JOY_BYTE JOY0_L+16, 8
	_JOY_BYTE JOY0_H+16, 9
	_JOY_BYTE JOY0_L+20, 10
	_JOY_BYTE JOY0_H+20, 11

	; Mouse: add the movement, and keep the pointer on the screen
	lda MOUSE_X                 ; (the low byte first: it latches the high)
	sta mouse_dx
	add mouse_x
	sta mouse_x
	lda MOUSE_X+1
	sta mouse_dx+1
	adc mouse_x+1
	sta mouse_x+1
	lda MOUSE_Y
	sta mouse_dy
	add mouse_y
	sta mouse_y
	lda MOUSE_Y+1
	sta mouse_dy+1
	adc mouse_y+1
	sta mouse_y+1
	SET16 R6, 320
	lda VID_STATUS
	and #0b00001000              ; 640x480
	jmpz _iu_x
	SET16 R6, 640
_iu_x:
	LDBC mouse_x
	jsr _iu_clamp
	SET16 R6, 240
	lda VID_STATUS
	and #0b00001000
	jmpz _iu_y
	SET16 R6, 480
_iu_y:
	LDBC mouse_y
	jsr _iu_clamp
	lda MOUSE_BTN
	sta R5
	lda mouse_btn
	xnr #0
	and R5
	sta mouse_pressed
	lda R5
	sta mouse_btn
	lda MOUSE_WHEEL
	sta mouse_wheel

	; Keyboard: every byte waiting
_iu_kbd:
	lda KBD_STATUS
	and #1
	jmpz _iu_done
	lda KBD_DATA
	cpa #0xE0
	jpnz _iu_not_e0
	lda _kbd_prefix
	ora #2
	sta _kbd_prefix
	jmpr _iu_kbd
_iu_not_e0:
	cpa #0xF0
	jpnz _iu_code
	lda _kbd_prefix
	ora #1
	sta _kbd_prefix
	jmpr _iu_kbd
_iu_code:
	sta R7
	jsr _kbd_code
	lda #0
	sta _kbd_prefix
	jmpr _iu_kbd
_iu_done:
	rts

; BC -> a 16-bit variable, R6 = limit: keep it from 0 to limit - 1
_iu_clamp:
	inc bc
	lda (bc)
	jmpn _ic_zero
	dec bc
	lda (bc)
	sub R6
	inc bc
	lda (bc)
	sbc R6+1
	jmpc _ic_ok                 ; below the limit
	dec bc
	lda R6
	sub #1
	sta (bc)
	inc bc
	lda R6+1
	sbc #0
	sta (bc)
	rts
_ic_zero:
	lda #0
	sta (bc)
	dec bc
	sta (bc)
_ic_ok:
	rts

; A key's code, in R7, with _kbd_prefix
_kbd_code:
	; Its held bit
	lda R7
	and #7
	jsr _bitmask
	sta R6
	lda R7
	lsr a
	lsr a
	lsr a
	ldb a
	lda _kbd_prefix
	and #2
	jmpz _kc_index
	lda b
	add #32
	ldb a
_kc_index:
	lda b
	add #_kbd_held & 0xFF
	ldc a
	lda #_kbd_held >> 8
	adcz
	ldb a
	lda _kbd_prefix
	and #1
	jpnz _kc_up
	lda (bc)
	ora R6
	sta (bc)
	jmpr _kc_mods
_kc_up:
	lda R6
	xnr #0
	and (bc)
	sta (bc)
_kc_mods:
	; Modifiers, from the held bits: Shift $12 and $59, Ctrl $14 and E0 $14,
	; Alt $11 and E0 $11
	lda kbd_mods
	and #KMOD_CAPS
	sta R5
	lda _kbd_held + 2
	and #0b00000100
	ldb a
	lda _kbd_held + 11
	and #0b00000010
	ora b
	jmpz _kc_m1
	lda R5
	ora #KMOD_SHIFT
	sta R5
_kc_m1:
	lda _kbd_held + 2
	ora _kbd_held + 34
	and #0b00010000
	jmpz _kc_m2
	lda R5
	ora #KMOD_CTRL
	sta R5
_kc_m2:
	lda _kbd_held + 2
	ora _kbd_held + 34
	and #0b00000010
	jmpz _kc_m3
	lda R5
	ora #KMOD_ALT
	sta R5
_kc_m3:
	lda R5
	sta kbd_mods
	; A release ends here
	lda _kbd_prefix
	and #1
	jmpz _kc_press
	rts
_kc_press:
	lda key_presses
	inc a
	sta key_presses
	lda _kbd_prefix
	and #2
	jpnz _kc_ext
	lda R7
	cpa #0x58                    ; Caps Lock
	jpnz _kc_plain
	lda kbd_mods
	xor #KMOD_CAPS
	sta kbd_mods
	rts
_kc_plain:
	cpa #0x84
	jmpc _kc_done
	add #_kbd_plain & 0xFF
	ldc a
	lda #_kbd_plain >> 8
	adcz
	ldb a
	lda (bc)
	jmpz _kc_done
	sta R6
	cpa #97
	jpnc _kc_other
	cpa #122 + 1
	jpnc _kc_letter
_kc_other:
	lda kbd_mods
	and #KMOD_SHIFT
	jmpz _kc_unshifted
	lda R7
	add #_kbd_shift & 0xFF
	ldc a
	lda #_kbd_shift >> 8
	adcz
	ldb a
	lda (bc)
	jmpr _kc_push
_kc_unshifted:
	lda R6
	jmpr _kc_push
_kc_letter:
	lda kbd_mods
	and #KMOD_CTRL
	jmpz _kc_case
	lda R6
	and #0x1F                    ; Ctrl+letter: 1-26
	jmpr _kc_push
_kc_case:
	lda kbd_mods                ; capital with Shift or Caps Lock, not both
	and #KMOD_SHIFT | KMOD_CAPS
	cpa #KMOD_SHIFT
	jmpz _kc_upper
	cpa #KMOD_CAPS
	jmpz _kc_upper
	lda R6
	jmpr _kc_push
_kc_upper:
	lda R6
	sub #97 - 65
	jmpr _kc_push
_kc_ext:
	LDDD _kbd_ext
	ldb R7
_kc_ext_loop:
	lda (dd)
	jmpz _kc_done
	cpa b
	jmpz _kc_ext_found
	inc dd
	inc dd
	jmpr _kc_ext_loop
_kc_ext_found:
	inc dd
	lda (dd)
_kc_push:
	sta R6
	lda _kbd_qn
	cpa #8
	jmpc _kc_done               ; full
	add _kbd_qr
	and #7
	add #_kbd_q & 0xFF
	ldc a
	lda #_kbd_q >> 8
	adcz
	ldb a
	lda R6
	sta (bc)
	lda _kbd_qn
	inc a
	sta _kbd_qn
_kc_done:
	rts

_kbd_plain:				; scan codes $00-$83, no Shift
	.byte 0x00, 0x99, 0x00, 0x95, 0x93, 0x91, 0x92, 0x9C, 0x00, 0x9A, 0x98, 0x96	; $00
	.byte 0x94, 0x09, 0x60, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x71, 0x31, 0x00	; $0C
	.byte 0x00, 0x00, 0x7A, 0x73, 0x61, 0x77, 0x32, 0x00, 0x00, 0x63, 0x78, 0x64	; $18
	.byte 0x65, 0x34, 0x33, 0x00, 0x00, 0x20, 0x76, 0x66, 0x74, 0x72, 0x35, 0x00	; $24
	.byte 0x00, 0x6E, 0x62, 0x68, 0x67, 0x79, 0x36, 0x00, 0x00, 0x00, 0x6D, 0x6A	; $30
	.byte 0x75, 0x37, 0x38, 0x00, 0x00, 0x2C, 0x6B, 0x69, 0x6F, 0x30, 0x39, 0x00	; $3C
	.byte 0x00, 0x2E, 0x2F, 0x6C, 0x3B, 0x70, 0x2D, 0x00, 0x00, 0x00, 0x27, 0x00	; $48
	.byte 0x5B, 0x3D, 0x00, 0x00, 0x00, 0x00, 0x0D, 0x5D, 0x00, 0x5C, 0x00, 0x00	; $54
	.byte 0x00, 0x5C, 0x00, 0x00, 0x00, 0x00, 0x08, 0x00, 0x00, 0x31, 0x00, 0x34	; $60
	.byte 0x37, 0x00, 0x00, 0x00, 0x30, 0x2E, 0x32, 0x35, 0x36, 0x38, 0x1B, 0x00	; $6C
	.byte 0x9B, 0x2B, 0x33, 0x2D, 0x2A, 0x39, 0x00, 0x00, 0x00, 0x00, 0x00, 0x97	; $78
_kbd_shift:				; with Shift
	.byte 0x00, 0x99, 0x00, 0x95, 0x93, 0x91, 0x92, 0x9C, 0x00, 0x9A, 0x98, 0x96	; $00
	.byte 0x94, 0x09, 0x7E, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x51, 0x21, 0x00	; $0C
	.byte 0x00, 0x00, 0x5A, 0x53, 0x41, 0x57, 0x40, 0x00, 0x00, 0x43, 0x58, 0x44	; $18
	.byte 0x45, 0x24, 0x23, 0x00, 0x00, 0x20, 0x56, 0x46, 0x54, 0x52, 0x25, 0x00	; $24
	.byte 0x00, 0x4E, 0x42, 0x48, 0x47, 0x59, 0x5E, 0x00, 0x00, 0x00, 0x4D, 0x4A	; $30
	.byte 0x55, 0x26, 0x2A, 0x00, 0x00, 0x3C, 0x4B, 0x49, 0x4F, 0x29, 0x28, 0x00	; $3C
	.byte 0x00, 0x3E, 0x3F, 0x4C, 0x3A, 0x50, 0x5F, 0x00, 0x00, 0x00, 0x22, 0x00	; $48
	.byte 0x7B, 0x2B, 0x00, 0x00, 0x00, 0x00, 0x0D, 0x7D, 0x00, 0x7C, 0x00, 0x00	; $54
	.byte 0x00, 0x7C, 0x00, 0x00, 0x00, 0x00, 0x08, 0x00, 0x00, 0x31, 0x00, 0x34	; $60
	.byte 0x37, 0x00, 0x00, 0x00, 0x30, 0x2E, 0x32, 0x35, 0x36, 0x38, 0x1B, 0x00	; $6C
	.byte 0x9B, 0x2B, 0x33, 0x2D, 0x2A, 0x39, 0x00, 0x00, 0x00, 0x00, 0x00, 0x97	; $78
_kbd_ext:				; extended (E0) scan codes: code, key; 0 ends
	.byte 0x75, KEY_UP
	.byte 0x72, KEY_DOWN
	.byte 0x6B, KEY_LEFT
	.byte 0x74, KEY_RIGHT
	.byte 0x6C, KEY_HOME
	.byte 0x69, KEY_END
	.byte 0x7D, KEY_PGUP
	.byte 0x7A, KEY_PGDN
	.byte 0x70, KEY_INSERT
	.byte 0x71, KEY_DELETE
	.byte 0x5A, KEY_ENTER
	.byte 0x4A, 47
	.byte 0
