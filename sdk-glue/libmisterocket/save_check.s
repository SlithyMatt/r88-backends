; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused save_check

	.include "sdk_all.inc"
	.section .text.save_check,"ax",@progbits
	.globl save_check
	.type save_check, @function
; MiSTeRocket SDK: Save RAM
;
;   save_check  BC -> 4 bytes: carry clear if Save RAM starts with them (the
;               program's signature), set if not (no save data yet)
;   save_format BC -> 4 bytes: clear Save RAM, and put them at its start
;   save_read   BC = destination (CPU address), DD = Save RAM offset
;               (0-$7FFF), EE = length: copy from Save RAM
;   save_write  BC = Save RAM offset, DD = source (CPU address), EE = length:
;               copy into Save RAM
;
; Save RAM is 32 KB at pages $8100-$8103 (PAGE_SAVE). The core writes it to the
; program's save file half a second after the last change, so writing it is
; all a program needs to do. save_check and save_format use the SDK window;
; save_read and save_write use DMA channel 0.

save_check:
	WINDOW_OPEN PAGE_SAVE
	LDDD SDK_WINDOW
	lda #4
	sta R6
_sc_loop:
	lda (dd)
	sta R7
	lda (bc)
	xor R7
	jpnz _sc_bad
	inc bc
	inc dd
	lda R6
	dec a
	sta R6
	jpnz _sc_loop
	WINDOW_CLOSE
	clc
	rts
_sc_bad:
	WINDOW_CLOSE
	sec
	rts
