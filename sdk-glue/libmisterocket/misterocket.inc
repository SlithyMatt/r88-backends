; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; MiSTeRocket hardware definitions for GNU as (r88-elf-as)
; See docs/IO.md for the full description of each register.

; ---------------------------------------------------------------------------
; MMU: slot n ($n000 * 2) page number, low byte at MMU_SLOTn, high at +1
; ---------------------------------------------------------------------------
MMU_SLOT0       = 0xFE00         ; $0000-$1FFF
MMU_SLOT1       = 0xFE02         ; $2000-$3FFF
MMU_SLOT2       = 0xFE04         ; $4000-$5FFF
MMU_SLOT3       = 0xFE06         ; $6000-$7FFF
MMU_SLOT4       = 0xFE08         ; $8000-$9FFF
MMU_SLOT5       = 0xFE0A         ; $A000-$BFFF
MMU_SLOT6       = 0xFE0C         ; $C000-$DFFF
MMU_SLOT7       = 0xFE0E         ; $E000-$FFFF (I/O page $FE00-$FEFF always on top)

; Page numbers
PAGE_SDRAM      = 0x0000         ; + n: SDRAM bytes n*$2000 to n*$2000+$1FFF ($0000-$0FFF)
PAGE_VRAM       = 0x8000         ; + n: VRAM bytes n*$2000 to n*$2000+$1FFF (n = 0-15)
PAGE_SAVE       = 0x8100         ; + n: Save RAM bytes n*$2000 to n*$2000+$1FFF (n = 0-3)
PAGE_VDP_TABLES = 0x8200         ; sprites 0-127 at offset $000, palette at $400 (4 bytes per entry: R, G, B, -)
PAGE_SPRITES    = 0x8201         ; all 512 sprites, at offset 8 * n
PAGE_DISK       = 0x8300         ; + n: data disk buffer bytes n*$2000 to n*$2000+$1FFF (n = 0-1)

; ---------------------------------------------------------------------------
; System
; ---------------------------------------------------------------------------
SYS_ID          = 0xFE10         ; reads $52 ('R')
SYS_VER         = 0xFE11
FRAME_L         = 0xFE12         ; reading latches FRAME_H
FRAME_H         = 0xFE13
RANDOM          = 0xFE14
LOAD_SIZE       = 0xFE15         ; 3 bytes, low first
IRQ_STATUS      = 0xFE18
IRQ_ENABLE      = 0xFE19
NMI_CTRL        = 0xFE1A         ; bit 0: run the NMI timer
NMI_PERIOD      = 0xFE1B         ; 3 bytes, low first: microseconds between NMIs

IRQ_FRAME       = 0b00000001     ; write 1 to IRQ_STATUS to clear
IRQ_KEYBOARD    = 0b00000010     ; set while the keyboard FIFO has data
IRQ_RASTER      = 0b00000100     ; write 1 to IRQ_STATUS to clear
IRQ_PCM         = 0b00001000     ; set while PCM_END is non-zero
IRQ_FM          = 0b00010000     ; set while a YM2151 timer flag is set (enabled in its register $14)
IRQ_DMA         = 0b00100000     ; DMA channel 0 done; write 1 to IRQ_STATUS to clear
IRQ_DMA0        = IRQ_DMA
IRQ_DMA1        = 0b01000000     ; DMA channel 1 done; write 1 to IRQ_STATUS to clear
IRQ_DISK        = 0b10000000     ; a data disk command ended; write 1 to IRQ_STATUS to clear

; ---------------------------------------------------------------------------
; DMA: addresses are a 13-bit offset and a page, as in the MMU. Channel 0's
; registers; channel 1 has the same ones at DMA1_ (the same + $80).
; ---------------------------------------------------------------------------
DMA_SRC         = 0xFE20         ; 2 bytes, source offset ($0000-$1FFF)
DMA_SRC_PAGE    = 0xFE22         ; 2 bytes, source page
DMA_DST         = 0xFE24         ; 2 bytes, destination offset
DMA_DST_PAGE    = 0xFE26         ; 2 bytes, destination page
DMA_SRC_STEP    = 0xFE28         ; 2 bytes, signed, added to the source per byte (1 at reset)
DMA_DST_STEP    = 0xFE2A         ; 2 bytes, signed, added to the destination per byte (1 at reset)
DMA_LEN         = 0xFE2C         ; 3 bytes, low first: bytes to move
DMA_FILL        = 0xFE2F         ; the byte written in fill mode
DMA_CTRL        = 0xFE30         ; bit 0: fill, bit 1: start at the next vertical blank
DMA_START       = 0xFE31         ; write 1: start, 0: stop; read: bit 7 busy, bit 6 waiting for vblank

DMA1            = 0x80           ; add to a channel 0 register for channel 1's
DMA1_SRC        = DMA_SRC + DMA1
DMA1_SRC_PAGE   = DMA_SRC_PAGE + DMA1
DMA1_DST        = DMA_DST + DMA1
DMA1_DST_PAGE   = DMA_DST_PAGE + DMA1
DMA1_SRC_STEP   = DMA_SRC_STEP + DMA1
DMA1_DST_STEP   = DMA_DST_STEP + DMA1
DMA1_LEN        = DMA_LEN + DMA1
DMA1_FILL       = DMA_FILL + DMA1
DMA1_CTRL       = DMA_CTRL + DMA1
DMA1_START      = DMA_START + DMA1

DMA_FILL_MODE   = 0b00000001     ; DMA_CTRL
DMA_ON_VBLANK   = 0b00000010
DMA_BUSY        = 0b10000000     ; DMA_START
DMA_WAITING     = 0b01000000

; ---------------------------------------------------------------------------
; Video
; ---------------------------------------------------------------------------
VID_CTRL        = 0xFE40         ; bits 0-2: layers 0-2 on, 3: sprites on, 7: 640x480
VID_BACKDROP    = 0xFE41
VID_LINE        = 0xFE45         ; 2 bytes, current line
VID_STATUS      = 0xFE47         ; bits: 0 vblank, 1 sprite overflow, 2 sprite collision, 3 640x480
VID_IRQ_LINE    = 0xFE48         ; 2 bytes, line of the raster interrupt
SPR_BASE        = 0xFE4A         ; 2 bytes: the first sprite table entry scanned (0-511)
SPR_COUNT       = 0xFE4C         ; 2 bytes: entries scanned (128 at reset, up to 512)

VID_L0          = 0b00000001     ; VID_CTRL
VID_L1          = 0b00000010
VID_L2          = 0b00000100
VID_SPRITES     = 0b00001000
VID_HIRES       = 0b10000000

; Layer n registers at L0_xxx + LAYER_STRIDE * n
LAYER_STRIDE    = 0x10
L0_CTRL         = 0xFE50         ; bits 1-0 depth, 2 bitmap, 3 16x16 tiles, 5-4 map width, 7-6 map height
L0_OPT          = 0xFE51         ; bits 3-0 bitmap palette offset, 4 line scroll table on
L0_MAP          = 0xFE52         ; 3 bytes, VRAM address of the tile map or bitmap
L0_TILES        = 0xFE55         ; 3 bytes, VRAM address of the tile graphics
L0_HSCROLL      = 0xFE58         ; 2 bytes
L0_VSCROLL      = 0xFE5A         ; 2 bytes
L0_LSCROLL      = 0xFE5C         ; 3 bytes, VRAM address of the line scroll table
L1_CTRL         = 0xFE60
L2_CTRL         = 0xFE70

LAYER_1BPP      = 0b00000000     ; Ln_CTRL
LAYER_2BPP      = 0b00000001
LAYER_4BPP      = 0b00000010
LAYER_8BPP      = 0b00000011
LAYER_BITMAP    = 0b00000100
LAYER_TILE16    = 0b00001000
LAYER_MAPW32    = 0b00000000
LAYER_MAPW64    = 0b00010000
LAYER_MAPW128   = 0b00100000
LAYER_MAPH32    = 0b00000000
LAYER_MAPH64    = 0b01000000
LAYER_MAPH128   = 0b10000000
LAYER_LSCROLL   = 0b00010000     ; Ln_OPT

; Sprite table: page PAGE_SPRITES, offset 8 * n for sprite n (0-511); sprites
; 0-127 also at page PAGE_VDP_TABLES, offset 8 * n
SPR_X           = 0             ; 2 bytes, 10 bits
SPR_Y           = 2             ; 2 bytes, 10 bits
SPR_GFX         = 4             ; 2 bytes, VRAM address / 32 (12 bits)
SPR_ATTR        = 6             ; bits 1-0 width, 3-2 height, 4 8 bpp, 5 H flip, 6 V flip
SPR_PAL         = 7             ; bits 3-0 palette offset, 5-4 priority, 7 on

SPR_W8          = 0b00000000     ; SPR_ATTR
SPR_W16         = 0b00000001
SPR_W32         = 0b00000010
SPR_W64         = 0b00000011
SPR_H8          = 0b00000000
SPR_H16         = 0b00000100
SPR_H32         = 0b00001000
SPR_H64         = 0b00001100
SPR_8BPP        = 0b00010000
SPR_HFLIP       = 0b00100000
SPR_VFLIP       = 0b01000000
SPR_BEHIND      = 0b00000000     ; SPR_PAL priority: behind layer 0
SPR_ABOVE_L0    = 0b00010000     ; between layers 0 and 1
SPR_ABOVE_L1    = 0b00100000     ; between layers 1 and 2
SPR_FRONT       = 0b00110000     ; in front of all layers
SPR_ON          = 0b10000000

; Tile map entry (16 bits): bits 9-0 tile, 10 H flip, 11 V flip, 15-12 palette offset

SCREEN_WIDTH    = 320
SCREEN_HEIGHT   = 240

; ---------------------------------------------------------------------------
; Audio
; ---------------------------------------------------------------------------
PSG_SEL         = 0xFE80         ; voice for the next five registers (0-15)
PSG_FREQ        = 0xFE81         ; 2 bytes; plays at frequency * 0.745 Hz (A440 = 590)
PSG_VOL         = 0xFE83         ; bits 5-0 volume, 6 left on, 7 right on
PSG_WAVE        = 0xFE84
PSG_WIDTH       = 0xFE85         ; pulse width ($80 = square)
MIX_PSG         = 0xFE88         ; group volumes ($FF = full)
MIX_FM          = 0xFE89
MIX_PCM         = 0xFE8A
FM_ADDR         = 0xFE8C         ; YM2151 register number
FM_STATUS       = 0xFE8C         ; read: bit 7 busy, bits 1-0 timer flags
FM_DATA         = 0xFE8D         ; YM2151 register data
PCM_SEL         = 0xFE90         ; channel for the next registers (0-7)
PCM_START       = 0xFE91         ; 3 bytes, SDRAM byte address
PCM_LEN         = 0xFE94         ; 3 bytes, length in samples
PCM_LOOP        = 0xFE97         ; 3 bytes, sample to loop back to
PCM_PITCH       = 0xFE9A         ; 2 bytes, 4.12 step per output sample ($1000 = 48828 Hz)
PCM_VOL_L       = 0xFE9C
PCM_VOL_R       = 0xFE9D
PCM_CTRL        = 0xFE9E
PCM_END         = 0xFE9F         ; bit n: channel n ended (write 1 to clear)

PSG_LEFT        = 0b01000000     ; PSG_VOL
PSG_RIGHT       = 0b10000000
WAVE_PULSE      = 0             ; PSG_WAVE
WAVE_SAW        = 1
WAVE_TRIANGLE   = 2
WAVE_NOISE      = 3
FM_BUSY         = 0b10000000     ; FM_STATUS
PCM_PLAY        = 0b00000001     ; PCM_CTRL
PCM_REPEAT      = 0b00000010     ; loop from PCM_LOOP at the end
PCM_16BIT       = 0b00000100

; ---------------------------------------------------------------------------
; Input
; ---------------------------------------------------------------------------
JOY0_L          = 0xFEC0         ; player n at JOY0_L + 4n
JOY0_H          = 0xFEC1
JOY0_AX         = 0xFEC2
JOY0_AY         = 0xFEC3
KBD_DATA        = 0xFED8
KBD_STATUS      = 0xFED9
MOUSE_X         = 0xFEDA         ; 2 bytes, signed: movement right since the last read of MOUSE_X
MOUSE_Y         = 0xFEDC         ; 2 bytes, signed: movement down since the last read of MOUSE_Y
MOUSE_BTN       = 0xFEDE         ; bit 0 left, 1 right, 2 middle
MOUSE_WHEEL     = 0xFEDF         ; signed: wheel movement since the last read

JOY_RIGHT       = 0b00000001     ; JOYn_L
JOY_LEFT        = 0b00000010
JOY_DOWN        = 0b00000100
JOY_UP          = 0b00001000
JOY_A           = 0b00010000
JOY_B           = 0b00100000
JOY_X           = 0b01000000
JOY_Y           = 0b10000000
JOY_L           = 0b00000001     ; JOYn_H
JOY_R           = 0b00000010
JOY_SELECT      = 0b00000100
JOY_START       = 0b00001000

; ---------------------------------------------------------------------------
; Data disk: the file mounted with Mount Data, in 512-byte blocks, through a
; 16 KB buffer at pages PAGE_DISK and PAGE_DISK+1 (32 blocks)
; ---------------------------------------------------------------------------
DISK_LBA        = 0xFEE0         ; 4 bytes, low first: block number in the file
DISK_BUF        = 0xFEE4         ; buffer block (0-31)
DISK_COUNT      = 0xFEE5         ; blocks to transfer (0-255; the buffer block wraps)
DISK_CMD        = 0xFEE6         ; write DISK_READ or DISK_WRITE; read: bit 7 busy, bit 6 error
DISK_STATUS     = 0xFEE7         ; bit 0 mounted, bit 1 read-only
DISK_SIZE       = 0xFEE8         ; 4 bytes, low first: the file's size in blocks

DISK_READ       = 1             ; DISK_CMD
DISK_WRITE      = 2
DISK_BUSY       = 0b10000000
DISK_ERROR      = 0b01000000
DISK_MOUNTED    = 0b00000001     ; DISK_STATUS
DISK_READONLY   = 0b00000010

; ---------------------------------------------------------------------------
; CPU vectors (RAM in slot 7; a program writes its own)
; ---------------------------------------------------------------------------
VEC_IRQ         = 0xFFFA
VEC_NMI         = 0xFFFC
VEC_RESET       = 0xFFFE         ; used by the RST instruction; power-on/reset starts at $0000
