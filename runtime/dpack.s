; The end of the double routines (dadd.s, dmul.s, ddiv.s, dconv.s): the
; exponent's range, rounding, packing into BC, DD, EE and __r0, and the
; special results, then restoring the callee-saved __r8-__r15 that each
; routine pushed at its start (__r88_df_save) and returning. Each
; routine jumps here with its own caller's return address on the stack, so
; these are in the main code bank (.text.fixed.*), where a jump from any
; bank reaches.
;
; In the pseudo-registers:
;   __r8-__r11  W, the mantissa, 64 bits: the 53 of the result (the
;               hidden bit at bit 60, bits 63-61 clear) and 8 below for
;               rounding, the lowest of them sticky
;   __r0        E, the biased exponent, 16 bits, signed: any value for
;               __r88_df_finish; 1-2047 for __r88_df_round (1 also for a
;               subnormal, whose hidden bit is clear)
;   __r5        the sign, in bit 7

W = __r8
E = __r0
SA = __r5
STK = __r12		; sticky, while a tiny result shifts right
T = __r12+1

	.section .text.fixed.__r88_df_pack,"ax"

; Called (jsr) first thing by each routine: push __r8-__r15 under its
; return address, for __r88_df_ret to restore. Keeps BC, DD, EE and
; __r0-__r6 (the arguments); clobbers A and __r7.
	.globl __r88_df_save
	.type __r88_df_save,@function
__r88_df_save:
	pla
	sta __r7
	pla
	sta __r7+1
	.irp r, __r8, __r8+1, __r9, __r9+1, __r10, __r10+1, __r11, __r11+1, __r12, __r12+1, __r13, __r13+1, __r14, __r14+1, __r15, __r15+1
	lda \r
	pha
	.endr
	lda __r7+1
	pha
	lda __r7
	pha
	rts
	.size __r88_df_save, .-__r88_df_save

; The exponent in E: 2047 or more is infinity; below 1, the mantissa
; shifts right (keeping what goes out as sticky) to make a subnormal of
; exponent 1. Then round and pack.
	.globl __r88_df_finish
	.type __r88_df_finish,@function
__r88_df_finish:
	lda E+1
	jmpn .Ltiny
	cpa #8
	jpnc 1f
	jmp __r88_df_inf	; 2048 or more
1:	cpa #7
	jpnz 2f
	lda E
	cpa #$FF
	jpnz 2f
	jmp __r88_df_inf	; 2047
2:	lda E
	ora E+1
	jmpz .Ltiny		; 0
	jmp __r88_df_round
.Ltiny:
	lda #1			; shift by 1 - E
	sub E
	ldc a
	ldaz
	sbc E+1
	jpnz .Lgone		; 256 or more
	cpc #64
	jpnc .Lshift
.Lgone:
	ldaz			; all below the last bit: only sticky
	.irp k, 1, 2, 3, 4, 5, 6, 7
	sta W+\k
	.endr
	lda #1
	sta W
	jmpr .Lsubnormal
.Lshift:
	ldaz
	sta STK
.Lbytes:
	cpc #8
	jpnc .Lbits
	lda STK
	ora W
	sta STK
	.irp k, 0, 1, 2, 3, 4, 5, 6
	lda W+\k+1
	sta W+\k
	.endr
	ldaz
	sta W+7
	lda c
	sub #8
	ldc a
	jmpr .Lbytes
.Lbits:
	cpcz
	jmpz .Lsticky
.Lbit:
	lsr W+7
	.irp k, 6, 5, 4, 3, 2, 1, 0
	ror W+\k
	.endr
	jpnc 1f
	lda #1
	sta STK
1:	dec c
	jpnz .Lbit
.Lsticky:
	lda STK
	jmpz .Lsubnormal
	lda W
	ora #1
	sta W
.Lsubnormal:
	lda #1
	sta E
	ldaz
	sta E+1
	; (on into __r88_df_round)
	.size __r88_df_finish, .-__r88_df_finish

; Round to nearest, ties to even, on the low byte, then pack
	.globl __r88_df_round
	.type __r88_df_round,@function
__r88_df_round:
	lda W
	cpa #$80
	jpnc .Lpack		; below half
	jpnz .Lup		; above half
	lda W+1
	lsr a
	jpnc .Lpack		; a tie, and already even
.Lup:
	lda W+1
	add #1
	sta W+1
	.irp k, 2, 3, 4, 5, 6, 7
	lda W+\k
	adcz
	sta W+\k
	.endr

	; sign | (E - 1) << 52 + the mantissa (W >> 8): the hidden bit adds
	; the last 1 to the exponent, a subnormal (exponent 1, no hidden bit)
	; gets 0, and a mantissa that rounded up to 2^53 adds 2. An exponent
	; of 2047 is infinity, mantissa 0.
.Lpack:
	lda E			; B:A = (E - 1) << 4
	sub #1
	sta T
	lda E+1
	sbcz
	ldb a
	lda T
	.rept 4
	asl a
	rol b
	.endr
	add W+7			; bits 55-48, and the exponent's low bits
	sta __r0
	lda b
	adcz
	ora SA
	sta __r0+1
	ldb W+6
	ldc W+5
	exe
	ldb W+4
	ldc W+3
	exd
	ldb W+2
	ldc W+1
	jmp __r88_df_ret
	.size __r88_df_round, .-__r88_df_round

; Infinity, with the sign
	.globl __r88_df_inf
	.type __r88_df_inf,@function
__r88_df_inf:
	lda #$F0
	sta __r0
	lda #$7F
	ora SA
	sta __r0+1
	jmpr .Lzeros
	.size __r88_df_inf, .-__r88_df_inf

; Zero, with the sign
	.globl __r88_df_zero
	.type __r88_df_zero,@function
__r88_df_zero:
	ldaz
	sta __r0
	lda SA
	and #$80
	sta __r0+1
	jmpr .Lzeros
	.size __r88_df_zero, .-__r88_df_zero

; The default NaN, $7FF8000000000000
	.globl __r88_df_nan
	.type __r88_df_nan,@function
__r88_df_nan:
	lda #$F8
	sta __r0
	lda #$7F
	sta __r0+1
.Lzeros:
	ldbz
	ldcz
	exe
	ldbz
	ldcz
	exd
	ldbz
	ldcz
	jmpr __r88_df_ret
	.size __r88_df_nan, .-__r88_df_nan

; Return the double at W as it is (an operand, unchanged)
	.globl __r88_df_retw
	.type __r88_df_retw,@function
__r88_df_retw:
	lda W+6
	sta __r0
	lda W+7
	sta __r0+1
	ldb W+5
	ldc W+4
	exe
	ldb W+3
	ldc W+2
	exd
	ldb W+1
	ldc W
	jmpr __r88_df_ret
	.size __r88_df_retw, .-__r88_df_retw

; Return the double at __r1-__r4 as it is (the second operand)
	.globl __r88_df_retb
	.type __r88_df_retb,@function
__r88_df_retb:
	lda __r4
	sta __r0
	lda __r4+1
	sta __r0+1
	ldb __r3+1
	ldc __r3
	exe
	ldb __r2+1
	ldc __r2
	exd
	ldb __r1+1
	ldc __r1
	; (on into __r88_df_ret)
	.size __r88_df_retb, .-__r88_df_retb

; The result is in BC, DD, EE and __r0: restore __r8-__r15, and return
	.globl __r88_df_ret
	.type __r88_df_ret,@function
__r88_df_ret:
	.irp r, __r15+1, __r15, __r14+1, __r14, __r13+1, __r13, __r12+1, __r12, __r11+1, __r11, __r10+1, __r10, __r9+1, __r9, __r8+1, __r8
	pla
	sta \r
	.endr
	rts
	.size __r88_df_ret, .-__r88_df_ret

	.section .note.GNU-stack,"",@progbits
