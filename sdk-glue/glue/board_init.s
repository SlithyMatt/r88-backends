; libmisterocket: the board init for C programs
;
; crt0 calls __r88_board_init after it has set SP, cleared .bss and copied
; .data, and before the constructors and main. It does what _sdk_start
; does for an assembly program, less what crt0 has done: it clears the SDK
; workspace ($FF00-$FFF9), points the IRQ and NMI vectors at the SDK's
; dispatchers, seeds sdk_rand and turns on the frame interrupt. Being in
; libmisterocket, it is linked whenever the program is linked with it, as
; r88-elf-gcc and clang do for -mboard=misterocket; without it, the linker
; scripts' default does nothing.

	.include "sdk_all.inc"
	.section .text.__r88_board_init,"ax",@progbits
	.globl __r88_board_init
	.type __r88_board_init, @function

__r88_board_init:
	; The workspace, by the CPU: 250 bytes, and DMA would have to wait
	; for crt0's copy
	ldb #0xFF
	ldc #0x00
	ldaz
__r88_board_init_clear:
	sta (bc)
	inc c
	cpc #0xFA
	jpnz __r88_board_init_clear

	SET16 VEC_IRQ, _sdk_irq
	SET16 VEC_NMI, _sdk_nmi
	lda RANDOM
	sta seed
	lda RANDOM
	ora #1                      ; never 0
	sta seed+1
	SET8 IRQ_ENABLE, IRQ_FRAME
	cli
	rts
	.size __r88_board_init, .-__r88_board_init
