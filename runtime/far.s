; Far data access (DESIGN.md 7.3): what the compiler calls for a load or
; store through a __far pointer, a 32-bit linear address (page * $2000 +
; offset):
;   u8  __far_read8(u32 a)            in A
;   u16 __far_read16(u32 a)           in BC
;   u32 __far_read32(u32 a)           in BC and DD
;   void __far_write8(u32 a, u8 v)    v in A
;   void __far_write16(u32 a, u16 v)  v in EE
;   void __far_write32(u32 a, u32 v)  v in EE and __r0
; a is in BC (bits 15-0) and DD. Each maps a's page into the data window,
; slot 6, accesses it, and puts the window's page back, so they nest with
; the SDK's routines and are safe in interrupt handlers. A value of 2 or 4
; bytes may straddle a page boundary: the next page is mapped when the
; access reaches the window's end. A, BC, DD, EE, the flags and __r0-__r7
; are clobbered.
;
; MiSTeRocket only for now: the Rocket88 Computer's window is elsewhere
; (DESIGN.md 7.4).

MMU_SLOT6 = $FE0C		; the data window's page, 16 bits
WINDOW = $C0			; its address's high byte, $C000-$DFFF
PAGE = __r7			; scratch for __r88_far_map
V = __r1			; the value, 1 to 4 bytes

	.section .text.__far_access,"ax"

; Map a's page and BC = its address in the window. Keeps EE.
.Lmap:
	exd			; BC = bits 31-16, DD = bits 15-0
	stc PAGE
	stb PAGE+1
	exd
	lda b			; page = a >> 13: bits 28-13
	.rept 3
	asl a
	rol PAGE
	rol PAGE+1
	.endr
	lda PAGE
	sta MMU_SLOT6
	lda PAGE+1
	sta MMU_SLOT6+1
	lda b
	and #$1F
	ora #WINDOW
	ldb a
	rts

; BC += 1, mapping the next page at the window's end
.Lstep:
	inc bc
	lda b
	cpa #WINDOW + $20
	jpnz 1f
	ldb #WINDOW
	lda MMU_SLOT6
	add #1
	sta MMU_SLOT6
	lda MMU_SLOT6+1
	adcz
	sta MMU_SLOT6+1
1:	rts

; EE = the window's page now, to put back (keeps BC)
.macro save_slot
	exe
	ldc MMU_SLOT6
	ldb MMU_SLOT6+1
	exe
.endm

; Put the window's page back from EE (keeps A)
.macro restore_slot
	exe
	stc MMU_SLOT6
	stb MMU_SLOT6+1
.endm

	.globl __far_read8
	.type __far_read8,@function
__far_read8:
	save_slot
	jsr .Lmap
	lda (bc)
	restore_slot
	rts
	.size __far_read8, .-__far_read8

	.globl __far_read16
	.type __far_read16,@function
__far_read16:
	save_slot
	jsr .Lmap
	lda (bc)
	sta V
	jsr .Lstep
	lda (bc)
	sta V+1
	restore_slot
	ldc V
	ldb V+1
	rts
	.size __far_read16, .-__far_read16

	.globl __far_read32
	.type __far_read32,@function
__far_read32:
	save_slot
	jsr .Lmap
	lda (bc)
	sta V
	.irp k, 1, 2, 3
	jsr .Lstep
	lda (bc)
	sta V+\k
	.endr
	restore_slot
	ldc V+2
	ldb V+3
	exd
	ldc V
	ldb V+1
	rts
	.size __far_read32, .-__far_read32

	.globl __far_write8
	.type __far_write8,@function
__far_write8:
	sta V
	save_slot
	jsr .Lmap
	lda V
	sta (bc)
	restore_slot
	rts
	.size __far_write8, .-__far_write8

	.globl __far_write16
	.type __far_write16,@function
__far_write16:
	exe			; BC = v, EE = bits 15-0 of a
	stc V
	stb V+1
	ldc MMU_SLOT6		; BC = the window's page now
	ldb MMU_SLOT6+1
	exe			; and in EE
	jsr .Lmap
	lda V
	sta (bc)
	jsr .Lstep
	lda V+1
	sta (bc)
	restore_slot
	rts
	.size __far_write16, .-__far_write16

	.globl __far_write32
	.type __far_write32,@function
__far_write32:
	lda __r0
	sta V+2
	lda __r0+1
	sta V+3
	exe			; BC = bits 15-0 of v, EE = bits 15-0 of a
	stc V
	stb V+1
	ldc MMU_SLOT6		; BC = the window's page now
	ldb MMU_SLOT6+1
	exe			; and in EE
	jsr .Lmap
	lda V
	sta (bc)
	.irp k, 1, 2, 3
	jsr .Lstep
	lda V+\k
	sta (bc)
	.endr
	restore_slot
	rts
	.size __far_write32, .-__far_write32

	.section .note.GNU-stack,"",@progbits
