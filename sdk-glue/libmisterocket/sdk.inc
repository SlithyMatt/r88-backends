; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; MiSTeRocket SDK: definitions, workspace and macros
;
; A program includes this first and sdk.asm last:
;
;   .include "sdk.inc"
;   main:                   ; the SDK's startup code calls main
;       ...
;       rts
;   .include "sdk.asm"
;
; and is assembled with the SDK directory on the include path:
;
;   r88asm -I sdk -o game.R88 game.asm
;
; sdk.inc puts a jump to the SDK's startup code at $0000, where the core
; starts the program, so the program's own code follows it. Only the library
; routines the program uses are assembled (see .ifused in the r88asm README).
;
; Settings: define any of these before including sdk.inc to change them.
;   SDK_STACK       top of the stack; the first push goes to SDK_STACK-1 ($FE00)
;   SDK_RAM         start of the program's RAM, cleared at startup ($E000);
;                   from there up to SDK_STACK-1 is cleared
;   SDK_WINDOW_SLOT the MMU slot the SDK maps pages into for a moment (6); its
;                   page is put back afterward
;   SDK_IRQ_SAVE    1: the interrupt dispatcher saves R0-R7, so handlers can
;                   call SDK routines (1); 0 saves time
;   TEXT_...        the text layer: see text.asm
;
; See README.md in this directory for the memory map, the calling convention
; and every routine.

.include "misterocket.inc"

; ---------------------------------------------------------------------------
; Settings
; ---------------------------------------------------------------------------
.ifndef SDK_STACK
SDK_STACK       = 0xFE00
.endif
.ifndef SDK_RAM
SDK_RAM         = 0xE000
.endif
.ifndef SDK_WINDOW_SLOT
SDK_WINDOW_SLOT = 6
.endif
.ifndef SDK_IRQ_SAVE
SDK_IRQ_SAVE    = 1
.endif

.if SDK_STACK > 0xFE00
.error "SDK_STACK must be at most $FE00 (the I/O page is above it)"
.endif
.if SDK_WINDOW_SLOT > 6
.error "SDK_WINDOW_SLOT must be 0-6 (slot 7 holds the workspace and vectors)"
.endif

SDK_WINDOW      = SDK_WINDOW_SLOT << 13         ; CPU address of the window
SDK_WINDOW_MMU  = MMU_SLOT0 + (2 * SDK_WINDOW_SLOT)

; ---------------------------------------------------------------------------
; Workspace: $FF00-$FFF9, between the I/O page and the CPU's vectors
; ---------------------------------------------------------------------------
; Pseudo-registers: 16 bits each, low byte first. R0-R7 are arguments and
; scratch (any routine may change them); R8-R15 are kept by every routine.
R0 = 0xFF00
R1 = 0xFF02
R2 = 0xFF04
R3 = 0xFF06
R4 = 0xFF08
R5 = 0xFF0A
R6 = 0xFF0C
R7 = 0xFF0E
R8 = 0xFF10
R9 = 0xFF12
R10 = 0xFF14
R11 = 0xFF16
R12 = 0xFF18
R13 = 0xFF1A
R14 = 0xFF1C
R15 = 0xFF1E

; Interrupts (start.asm)
irq_handlers = 0xFF20 ; a handler for each IRQ_STATUS bit, 0 for none
nmi_handler = 0xFF30 ; 0 for none
frames = 0xFF32 ; frame interrupts since the program started
_irq_bits = 0xFF34 ; the sources being handled
seed = 0xFF35    ; sdk_rand's state

; Input (input.asm)
joy_held = 0xFF37 ; for players 0-5: JOYn_L, JOYn_H as of the last input_update
joy_pressed = 0xFF43 ; buttons that went down at the last input_update
joy_released = 0xFF4F ; buttons that went up
mouse_x = 0xFF5B ; the pointer, kept on the screen
mouse_y = 0xFF5D
mouse_btn = 0xFF5F ; MOUSE_BTN as of the last input_update
mouse_pressed = 0xFF60 ; buttons that went down
mouse_wheel = 0xFF61 ; wheel movement since the last input_update, signed
mouse_dx = 0xFF62 ; mouse movement right since the last input_update, signed
mouse_dy = 0xFF64 ; and down
kbd_mods = 0xFF66 ; KMOD_ bits: modifiers held, Caps Lock on
key_presses = 0xFF67 ; counts every key press (any key), wrapping
_kbd_prefix = 0xFF68 ; bit 0: $F0 (release) seen, bit 1: $E0 (extended) seen
_kbd_q = 0xFF69 ; characters waiting for key_get
_kbd_qr = 0xFF71
_kbd_qn = 0xFF72
_kbd_held = 0xFF73 ; a bit per scan code: 256 plain, then 128 extended

; Text (text.asm)
text_col = 0xFFA3
text_row = 0xFFA4
text_color = 0xFFA5 ; palette offset of the text, 0-15

_sdk_ws_end = 0xFFA6
.if _sdk_ws_end > 0xFFFA
.error "the SDK workspace overlaps the vectors"
.endif

; ---------------------------------------------------------------------------
; Values
; ---------------------------------------------------------------------------
; IRQ_STATUS bit numbers, for irq_set
IRQB_FRAME      = 0
IRQB_KEYBOARD   = 1
IRQB_RASTER     = 2
IRQB_PCM        = 3
IRQB_FM         = 4
IRQB_DMA0       = 5
IRQB_DMA1       = 6
IRQB_DISK       = 7

; kbd_mods
KMOD_SHIFT      = 0b00000001
KMOD_CTRL       = 0b00000010
KMOD_ALT        = 0b00000100
KMOD_CAPS       = 0b00001000     ; Caps Lock is on

; Keys from key_get that aren't characters
KEY_BACKSPACE   = 8
KEY_TAB         = 9
KEY_ENTER       = 13
KEY_ESC         = 27
KEY_UP          = 0x80
KEY_DOWN        = 0x81
KEY_LEFT        = 0x82
KEY_RIGHT       = 0x83
KEY_HOME        = 0x84
KEY_END         = 0x85
KEY_PGUP        = 0x86
KEY_PGDN        = 0x87
KEY_INSERT      = 0x88
KEY_DELETE      = 0x89
KEY_F1          = 0x91
KEY_F2          = 0x92
KEY_F3          = 0x93
KEY_F4          = 0x94
KEY_F5          = 0x95
KEY_F6          = 0x96
KEY_F7          = 0x97
KEY_F8          = 0x98
KEY_F9          = 0x99
KEY_F10         = 0x9A
KEY_F11         = 0x9B
KEY_F12         = 0x9C

; ---------------------------------------------------------------------------
; Macros
; ---------------------------------------------------------------------------
; Load a 16-bit value into BC, DD or EE (LDDD and LDEE keep BC)
.macro LDBC value
	ldb #hi(\value)
	ldc #lo(\value)
.endm
.macro LDDD value
	exd
	ldb #hi(\value)
	ldc #lo(\value)
	exd
.endm
.macro LDEE value
	exe
	ldb #hi(\value)
	ldc #lo(\value)
	exe
.endm

; Load BC from a 16-bit variable, or store BC in one
.macro LDBC_M addr
	ldb (\addr)+1
	ldc \addr
.endm
.macro STBC_M addr
	stb (\addr)+1
	stc \addr
.endm

; Store constants (uses A)
.macro SET8 addr, value
	lda #\value
	sta \addr
.endm
.macro SET16 addr, value
	lda #lo(\value)
	sta \addr
	lda #hi(\value)
	sta (\addr)+1
.endm
.macro SET24 addr, value
	SET16 \addr, \value
	lda #((\value) >> 16) & 0xFF
	sta (\addr)+2
.endm

; Copy a 16-bit variable (uses A)
.macro MOV16 dst, src
	lda \src
	sta \dst
	lda (\src)+1
	sta (\dst)+1
.endm

; Add a constant to a 16-bit variable (uses A)
.macro ADD16 addr, value
	lda \addr
	add #lo(\value)
	sta \addr
	lda (\addr)+1
	adc #hi(\value)
	sta (\addr)+1
.endm

; Increment a 16-bit variable (uses A)
.macro INC16 addr
	lda \addr
	inc a
	sta \addr
	lda (\addr)+1
	adcz
	sta (\addr)+1
.endm

; Push and pull BC, DD and EE
.macro PUSHBC
	phb
	phc
.endm
.macro PULLBC
	plc
	plb
.endm
.macro PUSHDD
	exd
	phb
	phc
	exd
.endm
.macro PULLDD
	exd
	plc
	plb
	exd
.endm
.macro PUSHEE
	exe
	phb
	phc
	exe
.endm
.macro PULLEE
	exe
	plc
	plb
	exe
.endm

; Map a page into an MMU slot (uses A)
.macro MAP slot, page
	lda #lo(\page)
	sta MMU_SLOT0 + (2 * (\slot))
	lda #hi(\page)
	sta MMU_SLOT0 + (2 * (\slot)) + 1
.endm

; The SDK's window: WINDOW_OPEN pushes the window slot's page and maps
; another; WINDOW_CLOSE puts the old page back. Between them, the page is at
; SDK_WINDOW. They must pair up in the same routine (uses A).
.macro WINDOW_OPEN page
	lda SDK_WINDOW_MMU
	pha
	lda SDK_WINDOW_MMU+1
	pha
	lda #lo(\page)
	sta SDK_WINDOW_MMU
	lda #hi(\page)
	sta SDK_WINDOW_MMU+1
.endm
.macro WINDOW_OPEN_DD             ; the same, with the page in DD
	lda SDK_WINDOW_MMU
	pha
	lda SDK_WINDOW_MMU+1
	pha
	exd
	stc SDK_WINDOW_MMU
	stb SDK_WINDOW_MMU+1
	exd
.endm
.macro WINDOW_CLOSE
	pla
	sta SDK_WINDOW_MMU+1
	pla
	sta SDK_WINDOW_MMU
.endm

; Install a handler for an interrupt source and enable it
.macro IRQ_SET bit, handler
	lda #\bit
	LDBC \handler
	jsr irq_set
.endm

; ---------------------------------------------------------------------------
; The program starts here, at $0000
; ---------------------------------------------------------------------------
