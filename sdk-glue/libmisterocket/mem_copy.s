; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .ifused mem_copy

	.include "sdk_all.inc"
	.section .text.mem_copy,"ax",@progbits
	.globl mem_copy
	.type mem_copy, @function

mem_copy:
	STBC_M R6                   ; destination
	exe
	STBC_M R5                   ; length
	exe
	lda R5
	ora R5+1
	jpnz _mc_go
	rts
_mc_go:
	jsr dma_wait
	SET16 R4, 1                 ; forward
	; Backward if the destination is after the source and they overlap:
	; 0 <= destination - source < length
	exd                         ; BC = source, DD = destination
	lda R6
	sub c
	sta R7
	lda R6+1
	sbc b
	jmpc _mc_set                ; destination < source
	sta R7+1
	lda R7
	sub R5
	lda R7+1
	sbc R5+1
	jpnc _mc_set                ; no overlap
	SET16 R4, 0xFFFF             ; backward: from the last byte of each
	lda R5
	sub #1
	sta R7
	lda R5+1
	sbc #0
	sta R7+1                    ; R7 = length - 1
	lda c
	add R7
	ldc a
	lda b
	adc R7+1
	ldb a                       ; source end
	lda R6
	add R7
	sta R6
	lda R6+1
	adc R7+1
	sta R6+1                    ; destination end
_mc_set:
	PUSHBC
	LDBC_M R6
	jsr _dma_dst_bc
	PULLBC
	jsr _dma_src_bc
	lda #0
	jmp _dma_tail
