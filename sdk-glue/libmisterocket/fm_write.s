; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused fm_write

	.include "sdk_all.inc"
	.section .text.fm_write,"ax",@progbits
	.globl fm_write
	.type fm_write, @function
; MiSTeRocket SDK: sound
;
;   fm_write    A = YM2151 register, C = value: waits while the chip is busy,
;               then writes
;   fm_patch    A = channel 0-7, BC -> a patch: pairs of (register for
;               channel 0, value), ending with a 0. The channel is added to
;               each register. Operator registers ($40-$FF) are 8 apart, in
;               the order M1, M2, C1, C2.
;   fm_note     A = channel, C = key code (octave in bits 6-4, note in 3-0):
;               key off, set the key code, key on with all four operators
;   fm_off      A = channel: key off
;   fm_kc       A = MIDI note number (13-108) -> A = YM2151 key code
;   psg_set     A = voice 0-15, BC = frequency, DD = PSG_VOL (volume 0-63,
;               PSG_LEFT, PSG_RIGHT), EE = waveform (WAVE_...), R0 = pulse width
;   psg_freq    A = voice, BC = frequency
;   psg_off     A = voice: volume 0
;   psg_note    A = MIDI note number (0-127) -> BC = PSG frequency
;   pcm_play    A = channel 0-7, BC -> 14 bytes: start (3), length (3), loop
;               point (3), pitch (2), left volume, right volume, and PCM_CTRL's
;               PCM_REPEAT and PCM_16BIT bits; the channel starts playing
;   pcm_stop    A = channel
;
; PSG frequency: Hz * 65536 / 48828 (A440 is 590). PCM pitch: $1000 plays
; samples at 48828 Hz; a sample recorded at r Hz is r * 4096 / 48828.

fm_write:
	ldb a
_fw_wait:
	lda FM_STATUS
	jmpn _fw_wait
	stb FM_ADDR
	stc FM_DATA
	rts
