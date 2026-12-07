; For Clang only (GCC has libgcc's): shifts of 32 and 64 bits by a
; variable count, or by a constant that isn't whole bytes, under their
; libgcc names. The count is an int, as libgcc's shift_count_type is a
; word; only its low byte is used.
;
; The value goes to the caller-saved pseudo-registers, low byte first,
; shifts there by whole bytes and then by bits, and comes back:
;   32 bits: BC, DD in; the count in EE; the bytes at __r0-__r1
;   64 bits: BC, DD, EE, __r0 in; the count in __r1; the bytes at
;            __r1-__r4
; C counts down. A, BC, DD, EE and the flags are clobbered, and __r0-__r4
; as said, as in any call.

; One byte towards the top: b[k] = b[k-1], b[0] = 0
.macro bytes_left base, n
	.irp k, 7, 6, 5, 4, 3, 2, 1
	.if \k < \n
	lda \base+\k-1
	sta \base+\k
	.endif
	.endr
	ldaz
	sta \base
.endm

; One byte towards the bottom: b[k] = b[k+1], the top filled with 0 or,
; if signed, the sign
.macro bytes_right base, n, signed
	.irp k, 0, 1, 2, 3, 4, 5, 6
	.if \k < \n - 1
	lda \base+\k+1
	sta \base+\k
	.endif
	.endr
	.if \signed
	lda \base+\n-1
	cpa #$80		; C = the sign
	ldaz
	sbcz			; 0 or $FF
	.else
	ldaz
	.endif
	sta \base+\n-1
.endm

.macro bits_left base, n
	asl \base
	.irp k, 1, 2, 3, 4, 5, 6, 7
	.if \k < \n
	rol \base+\k
	.endif
	.endr
.endm

.macro bits_right base, n, signed
	.if \signed
	lda \base+\n-1
	cpa #$80		; C = the sign
	ror \base+\n-1
	.else
	lsr \base+\n-1
	.endif
	.irp k, 6, 5, 4, 3, 2, 1, 0
	.if \k < \n - 1
	ror \base+\k
	.endif
	.endr
.endm

; Shift the n bytes at base by C: kind 0 left, 1 logical right,
; 2 arithmetic right
.macro core base, n, kind
1:	cpc #8
	jpnc 2f			; fewer than 8 left
	.if \kind == 0
	bytes_left \base, \n
	.else
	bytes_right \base, \n, \kind - 1
	.endif
	lda c
	sub #8
	ldc a
	jmpr 1b
2:	cpcz
	jpnz 3f
	jmpr 4f
3:
	.if \kind == 0
	bits_left \base, \n
	.else
	bits_right \base, \n, \kind - 1
	.endif
	dec c
	jpnz 3b
4:
.endm

.macro si3 name, kind
	.section .text.\name,"ax"
	.globl \name
	.type \name,@function
\name:
	stc __r0
	stb __r0+1
	exd
	stc __r1
	stb __r1+1
	exe			; C = the count
	core __r0, 4, \kind
	ldc __r1
	ldb __r1+1
	exd
	ldc __r0
	ldb __r0+1
	rts
	.size \name, .-\name
.endm

.macro di3 name, kind
	.section .text.\name,"ax"
	.globl \name
	.type \name,@function
\name:
	lda __r0		; the top word, to follow the others
	sta __r4
	lda __r0+1
	sta __r4+1
	lda __r1		; the count
	stc __r1
	stb __r1+1
	exd
	stc __r2
	stb __r2+1
	exe
	stc __r3
	stb __r3+1
	ldc a
	core __r1, 8, \kind
	ldc __r3
	ldb __r3+1
	exe
	ldc __r2
	ldb __r2+1
	exd
	ldc __r1
	ldb __r1+1
	lda __r4
	sta __r0
	lda __r4+1
	sta __r0+1
	rts
	.size \name, .-\name
.endm

	si3 __ashlsi3, 0
	si3 __lshrsi3, 1
	si3 __ashrsi3, 2
	di3 __ashldi3, 0
	di3 __lshrdi3, 1
	di3 __ashrdi3, 2

	.section .note.GNU-stack,"",@progbits
