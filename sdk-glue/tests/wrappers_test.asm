; Tests the C wrappers in sdk-glue/wrappers, turned back into r88asm by
; tools/gas2r88.py (tools/test_conversion.py builds and runs it). The
; results go to Save RAM at $100, where the test reads them from the save
; file:
;   +0 $52 when the test ran to the end
;   +1 save_check_ok with the signature Save RAM starts with (1)
;   +2 save_check_ok with another (0)
;   +3, +4 div8_qr(100, 7): quot, rem (14, 2)
;   +5, +6 div8_qr(200, 0): quot, rem (200, 0)
;   +7 disk_wait_ok with no command run (1)
;   +8 disk_read_ok with no data disk mounted (0)
;   +9 R8 after all the calls ($5A)

.include "sdk.inc"

main:
	SET8 R8, $5A

	LDBC sig
	jsr save_format
	LDBC sig
	jsr save_check_ok
	sta results+1
	LDBC other
	jsr save_check_ok
	sta results+2

	lda #100
	ldc #7
	jsr div8_qr
	stc results+3
	stb results+4
	lda #200
	ldc #0
	jsr div8_qr
	stc results+5
	stb results+6

	jsr disk_wait_ok
	sta results+7
	lda #1                      ; 1 block
	LDBC 0                      ; from block 0
	LDDD 0
	LDEE 0                      ; to buffer block 0
	jsr disk_read_ok
	sta results+8

	lda R8
	sta results+9
	lda #$52
	sta results

	LDBC $100                   ; Save RAM offset
	LDDD results
	LDEE 16
	jsr save_write
	rts

sig:    .byte "WRAP"
other:  .byte "NOPE"

.include "wrappers.asm"
.include "sdk.asm"

.org SDK_RAM
results: .res 16
