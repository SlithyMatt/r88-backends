; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; r88asm: .org $0000 (the linker script puts .text.entry first, at $0000)

	.include "sdk_all.inc"
	.section .text.entry,"ax",@progbits
	jmp _sdk_start
