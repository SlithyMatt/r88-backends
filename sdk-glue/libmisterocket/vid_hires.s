; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused vid_hires

	.include "sdk_all.inc"
	.section .text.vid_hires,"ax",@progbits
	.globl vid_hires
	.type vid_hires, @function
; MiSTeRocket SDK: video
;
;   vid_hires       A = 0: 320x240, otherwise 640x480 (from the next frame)
;   layer_on        A = layer 0-2: show it
;   layer_off       A = layer 0-2: hide it
;   sprites_on      show the sprites
;   sprites_off     hide them
;   layer_set       A = layer 0-2, BC -> 15 bytes for its registers, in order:
;                   CTRL, OPT, MAP (3), TILES (3), HSCROLL (2), VSCROLL (2),
;                   LSCROLL (3)
;   layer_scroll    A = layer 0-2, BC = horizontal scroll, DD = vertical
;   pal_set         A = palette index, BC -> red, green, blue
;   pal_load        A = first index, BC -> red, green, blue for each entry,
;                   DD = number of entries (1-256)
;   spr_set         BC = sprite 0-511, DD = X, EE = Y, R0 = graphics address
;                   in VRAM / 32, R1 = SPR_ATTR (size, depth, flips), R2 =
;                   SPR_PAL (palette offset, priority, SPR_ON)
;   spr_move        BC = sprite, DD = X, EE = Y
;   spr_hide        BC = sprite: turn it off
;   spr_hide_all    turn every sprite off
;
; See docs/IO.md for what the registers and sprite entries mean. pal_set,
; pal_load and the spr_ routines use the SDK window.

vid_hires:
	cpaz
	jmpz _vh_low
	lda VID_CTRL
	ora #VID_HIRES
	jmpr _vh_set
_vh_low:
	lda VID_CTRL
	and #(~VID_HIRES & 0xFFFF) & 0xFF
_vh_set:
	sta VID_CTRL
	rts
