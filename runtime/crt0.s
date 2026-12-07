; crt0 for C programs (v0): what runs from the image's first byte. Sets
; SP, clears .bss, calls main, and passes main's result to exit, which
; under mremu --semihost stops with its low byte as the exit code.
;
; .data is loaded with the image (bsp/*/ *.ld), so nothing copies it.

SEMI_PUTC = 0xFEF0
SEMI_EXIT = 0xFEF3

	.section .text.entry,"ax"
	.globl _start
	.globl __r88_crt0
_start:				; the linker scripts' ENTRY
__r88_crt0:
	lds __stack
	cld			; D is clear at every call (ABI.md 2)
	sei			; No interrupts until a program sets them up

	; Clear .bss, [__bss_start, __bss_end)
	ldb #hi(__bss_start)
	ldc #lo(__bss_start)
.Lclear:
	lda c
	cpa #lo(__bss_end)
	jpnz .Lzero
	lda b
	cpa #hi(__bss_end)
	jmpz .Lmain
.Lzero:
	ldaz
	sta (bc)
	inc bc
	jmpr .Lclear

.Lmain:
	jsr main
	; int main's result is in BC
	jmp exit

	.section .text.exit,"ax"
	.globl exit
	.globl _exit
	.type exit,@function
	.type _exit,@function
; void exit(int status), status in BC: stop. There is nothing to flush or
; run at exit yet. Test builds (as --defsym __r88_test=1) first write an
; EOT byte, so a harness can tell an exit from a run that mremu stopped
; after its --frames, which also ends with code 0.
exit:
_exit:
	.ifdef __r88_test
	lda #4
	sta SEMI_PUTC
	.endif
	lda c
	sta SEMI_EXIT
.Lhang:
	jmpr .Lhang
	.size exit, .-exit
	.size _exit, .-_exit

	.section .text.abort,"ax"
	.globl abort
	.type abort,@function
; void abort(void): exit with code 134, as a shell reports SIGABRT
abort:
	ldb #0
	ldc #134
	jmp exit
	.size abort, .-abort

	.section .note.GNU-stack,"",@progbits
