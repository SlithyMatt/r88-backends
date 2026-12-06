; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; MiSTeRocket SDK: controllers, keyboard and mouse
;
;   input_update    read the controllers, the mouse and the keyboard. Call it
;                   once a frame, as the main loop's first step. Afterward:
;     joy_held      12 bytes: JOYn_L, JOYn_H for players 0-5 (bits JOY_...)
;     joy_pressed   the same, for buttons that went down since the last call
;     joy_released  and for buttons that went up
;     mouse_x/y     the pointer, moved by the mouse and kept on the screen
;     mouse_btn     MOUSE_BTN; mouse_pressed: buttons that went down
;     mouse_wheel   wheel movement since the last call, signed
;     mouse_dx/dy   the mouse's movement since the last call, signed 16-bit
;     kbd_mods      KMOD_SHIFT, KMOD_CTRL, KMOD_ALT held, and KMOD_CAPS on
;     key_presses   counts every key press, of any key (wrapping at 256)
;   key_get         -> A: the next key pressed, as a character (US layout,
;                   with Shift, Caps Lock and Ctrl+letter) or a KEY_ code;
;                   0 if none. 8 keys are kept between calls.
;   key_held        A = PS/2 scan code, C = 1 for an extended ($E0) key, 0
;                   for others -> A = 1 if it is held, else 0
;
; input_update reads the keyboard FIFO itself, so a program that uses it
; shouldn't read KBD_DATA or enable the keyboard interrupt.

.macro _JOY_BYTE reg, i
	lda joy_held + (\i)            ; R5 = before, B = now
	sta R5
	lda \reg
	sta joy_held + (\i)
	ldb a
	lda R5
	xnr #0
	and b
	sta joy_pressed + (\i)
	lda b
	xnr #0
	and R5
	sta joy_released + (\i)
.endm
