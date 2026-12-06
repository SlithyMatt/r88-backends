; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; The workspace variables C code uses (see include/misterocket/sdk_defs.h),
; as absolute global symbols. This file has no code or data: the
; workspace is at fixed addresses, cleared by _sdk_start.

	.include "sdk_all.inc"
	.globl irq_handlers
	.type irq_handlers, @object
	.size irq_handlers, 16
	.globl nmi_handler
	.type nmi_handler, @object
	.size nmi_handler, 2
	.globl frames
	.type frames, @object
	.size frames, 2
	.globl seed
	.type seed, @object
	.size seed, 2
	.globl joy_held
	.type joy_held, @object
	.size joy_held, 12
	.globl joy_pressed
	.type joy_pressed, @object
	.size joy_pressed, 12
	.globl joy_released
	.type joy_released, @object
	.size joy_released, 12
	.globl mouse_x
	.type mouse_x, @object
	.size mouse_x, 2
	.globl mouse_y
	.type mouse_y, @object
	.size mouse_y, 2
	.globl mouse_btn
	.type mouse_btn, @object
	.size mouse_btn, 1
	.globl mouse_pressed
	.type mouse_pressed, @object
	.size mouse_pressed, 1
	.globl mouse_wheel
	.type mouse_wheel, @object
	.size mouse_wheel, 1
	.globl mouse_dx
	.type mouse_dx, @object
	.size mouse_dx, 2
	.globl mouse_dy
	.type mouse_dy, @object
	.size mouse_dy, 2
	.globl kbd_mods
	.type kbd_mods, @object
	.size kbd_mods, 1
	.globl key_presses
	.type key_presses, @object
	.size key_presses, 1
	.globl text_col
	.type text_col, @object
	.size text_col, 1
	.globl text_row
	.type text_row, @object
	.size text_row, 1
	.globl text_color
	.type text_color, @object
	.size text_color, 1
