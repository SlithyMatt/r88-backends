; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused psg_note

	.include "sdk_all.inc"
	.section .text.psg_note,"ax",@progbits
	.globl psg_note
	.type psg_note, @function

; From a table of the top octave (MIDI 116-127), halved for each octave down
psg_note:
	and #0x7F
	neg
	add #127                    ; semitones below 127
	ldc #12
	jsr div8                    ; A = octaves down, C = semitones
	sta R5
	lda #11
	sub c
	asl a
	add #_psg_notes & 0xFF
	ldc a
	lda #_psg_notes >> 8
	adcz
	ldb a
	lda (bc)
	sta R6
	inc bc
	lda (bc)
	ldb a
	ldc R6
	lda R5
	jmpz _pn_done
_pn_shift:
	lsr b
	ror c
	lda R5
	dec a
	sta R5
	jpnz _pn_shift
_pn_done:
	rts
_psg_notes:                     ; MIDI 116-127: Hz * 65536 / 48828
	.2byte 8919, 9449, 10011, 10606, 11237, 11905, 12613, 13363, 14157, 14999, 15891, 16836
