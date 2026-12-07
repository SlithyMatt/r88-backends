; crt0 for C programs: what runs from the program's entry (on MiSTeRocket,
; the image's first byte). It sets SP, clears .bss, copies .data's initial
; values, calls __r88_board_init, runs the constructors (.preinit_array,
; then .init_array), calls main, and passes main's result to exit.
;
; .data's initial values come from its load address, which every board
; script gives with __data_start, __data_load and __data_size:
;   - ROM-style scripts load it after the constants: the CPU copies it.
;   - MiSTeRocket's scripts load it beyond the first 64 KB, out of the
;     CPU's sight, and set __data_dma: DMA copies it, from the pages
;     __data_load_page and to __data_start_page. The OSD Reset restarts the
;     program without reloading the file, so every start gets pristine
;     values.
;
; __r88_board_init sets up the board before any C code runs. The scripts
; PROVIDE it as __r88_board_none, which does nothing; libmisterocket
; defines the MiSTeRocket one (interrupt vectors, the frame interrupt).
;
; exit (from the C library) runs the destructors and calls _exit, here,
; which stops: under mremu --semihost with the status's low byte as the
; exit code.

SEMI_PUTC = 0xFEF0
SEMI_EXIT = 0xFEF3
IRQ_STATUS = 0xFE18
IRQ_DMA = 0x20
DMA_SRC = 0xFE20
DMA_SRC_PAGE = 0xFE22
DMA_DST = 0xFE24
DMA_DST_PAGE = 0xFE26
DMA_SRC_STEP = 0xFE28
DMA_DST_STEP = 0xFE2A
DMA_LEN = 0xFE2C
DMA_CTRL = 0xFE30
DMA_START = 0xFE31

	; Defined only by the MiSTeRocket scripts: 0 elsewhere
	.weak __data_dma
	.weak __data_load_page
	.weak __data_start_page

	.section .text.entry,"ax"
	.globl _start
	.globl __r88_crt0
_start:				; the linker scripts' ENTRY
__r88_crt0:
	lds __stack
	cld			; D is clear at every call (ABI.md 2)
	sei			; No interrupts until the board init sets them up

	; Clear .bss, [__bss_start, __bss_end)
	ldb #hi(__bss_start)
	ldc #lo(__bss_start)
.Lclear:
	lda c
	cpa #lo(__bss_end)
	jpnz .Lzero
	lda b
	cpa #hi(__bss_end)
	jmpz .Ldata
.Lzero:
	ldaz
	sta (bc)
	inc bc
	jmpr .Lclear

	; Copy .data's __data_size bytes from __data_load to __data_start
.Ldata:
	lda #lo(__data_size)
	ora #hi(__data_size)
	jmpz .Linit
	lda #lo(__data_dma)
	ora #hi(__data_dma)
	jmpz .Lcpu_copy

	; By DMA, channel 0: addresses are an offset in a page (the register
	; keeps the offset's low 13 bits) and the page
.Ldma_idle:
	lda DMA_START
	jmpn .Ldma_idle
	lda #lo(__data_load)
	sta DMA_SRC
	lda #hi(__data_load)
	sta DMA_SRC+1
	lda #lo(__data_load_page)
	sta DMA_SRC_PAGE
	lda #hi(__data_load_page)
	sta DMA_SRC_PAGE+1
	lda #lo(__data_start)
	sta DMA_DST
	lda #hi(__data_start)
	sta DMA_DST+1
	lda #lo(__data_start_page)
	sta DMA_DST_PAGE
	lda #hi(__data_start_page)
	sta DMA_DST_PAGE+1
	lda #lo(__data_size)
	sta DMA_LEN
	lda #hi(__data_size)
	sta DMA_LEN+1
	lda #1
	sta DMA_SRC_STEP
	sta DMA_DST_STEP
	ldaz
	sta DMA_SRC_STEP+1
	sta DMA_DST_STEP+1
	sta DMA_LEN+2
	sta DMA_CTRL		; copy, now
	lda #1
	sta DMA_START
.Ldma_busy:
	lda DMA_START
	jmpn .Ldma_busy
	lda #IRQ_DMA		; it set its interrupt flag: clear it
	sta IRQ_STATUS
	jmpr .Linit

	; By the CPU: DD from, BC to, EE counts down
.Lcpu_copy:
	ldb #hi(__data_size)
	ldc #lo(__data_size)
	exe
	ldb #hi(__data_load)
	ldc #lo(__data_load)
	exd
	ldb #hi(__data_start)
	ldc #lo(__data_start)
.Lcopy:
	lda (dd)
	sta (bc)
	inc dd
	inc bc
	dec ee
	exe
	lda c
	ora b
	exe
	jpnz .Lcopy

.Linit:
	jsr __r88_board_init

	; The constructors: .preinit_array and .init_array, which the scripts
	; put together, from __preinit_array_start to __init_array_end
	ldb #hi(__preinit_array_start)
	ldc #lo(__preinit_array_start)
.Lctor:
	lda c
	cpa #lo(__init_array_end)
	jpnz .Lcall
	lda b
	cpa #hi(__init_array_end)
	jmpz .Lmain
.Lcall:
	phb
	phc
	jsr (bc)		; calls the function whose address is at BC
	plc
	plb
	inc bc
	inc bc
	jmpr .Lctor

.Lmain:
	; int main(int argc, char **argv): no arguments, argc 0 in BC and
	; argv NULL in DD
	ldb #0
	ldc #0
	exd
	ldb #0
	ldc #0
	jsr main
	; int main's result is in BC
	jmp exit

; The board init for a board that needs none. In .text.entry, which is
; always kept, since only the scripts refer to it.
	.globl __r88_board_none
	.type __r88_board_none,@function
__r88_board_none:
	rts
	.size __r88_board_none, .-__r88_board_none

	.section .text._exit,"ax"
	.globl _exit
	.type _exit,@function
; void _exit(int status), status in BC: stop. Test builds (as --defsym
; __r88_test=1) first write an EOT byte, so a harness can tell an exit
; from a run that mremu stopped after its --frames, which also ends with
; code 0.
_exit:
	.ifdef __r88_test
	lda #4
	sta SEMI_PUTC
	.endif
	lda c
	sta SEMI_EXIT
.Lhang:
	jmpr .Lhang
	.size _exit, .-_exit

	.section .note.GNU-stack,"",@progbits
