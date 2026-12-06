; Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
; MiSTeRocket SDK: a text layer, with the 8x8 font
;
;   text_init       set up the text layer: the font in VRAM, a clear map, the
;                   layer's registers, and the layer turned on. Palette entry
;                   241 (palette offset 15, pixel 1) is set to white, and the
;                   text color is 15.
;   text_clear      clear the text and move to the top left
;   text_at         A = column, C = row: where the next character goes
;   text_set_color  A = palette offset 0-15: characters use palette entry
;                   offset * 16 + 1
;   text_putc       A = character. 10 (\n) starts the next line.
;   text_print      BC = a string ending in 0
;   text_dec16      BC = a number, printed in decimal
;   text_dec16w     BC = a number, A = width: in decimal, with spaces in front
;                   to fill the width
;   text_dec8       A = a number, printed in decimal
;   text_hex16      BC = a number, printed as 4 hex digits
;   text_hex8       A = a number, printed as 2 hex digits
;
; Characters are printed left to right, going on to the next line after
; TEXT_COLS columns, and back to the top after TEXT_ROWS rows. Characters
; outside $20-$7E print as '?'. The cursor is in text_col and text_row, and
; the color in text_color.
;
; Settings: define any of these before including sdk.inc to change them.
;   TEXT_LAYER      the layer (2, the top one)
;   TEXT_MAP        VRAM address of the tile map ($1F000)
;   TEXT_FONT       VRAM address of the font: 96 tiles of 8 bytes ($1EC00)
;   TEXT_MAP_W      map width in tiles: 32, 64 or 128 (64)
;   TEXT_MAP_H      map height in tiles: 32, 64 or 128 (32)
;   TEXT_COLS       columns to use (40; 80 suits 640x480 with TEXT_MAP_W 128)
;   TEXT_ROWS       rows to use (30; 60 suits 640x480 with TEXT_MAP_H 64)
; The map takes TEXT_MAP_W * TEXT_MAP_H * 2 bytes of VRAM (4 KB by default).

.ifndef TEXT_LAYER
TEXT_LAYER  = 2
.endif
.ifndef TEXT_MAP
TEXT_MAP    = 0x1F000
.endif
.ifndef TEXT_FONT
TEXT_FONT   = 0x1EC00
.endif
.ifndef TEXT_MAP_W
TEXT_MAP_W  = 64
.endif
.ifndef TEXT_MAP_H
TEXT_MAP_H  = 32
.endif
.ifndef TEXT_COLS
TEXT_COLS   = 40
.endif
.ifndef TEXT_ROWS
TEXT_ROWS   = 30
.endif

.if TEXT_MAP_W == 32
_TEXT_MW    = LAYER_MAPW32
_TEXT_SHIFT = 6                 ; log2 of the bytes in a map row
.endif
.if TEXT_MAP_W == 64
_TEXT_MW    = LAYER_MAPW64
_TEXT_SHIFT = 7
.endif
.if TEXT_MAP_W == 128
_TEXT_MW    = LAYER_MAPW128
_TEXT_SHIFT = 8
.endif
.if TEXT_MAP_H == 32
_TEXT_MH    = LAYER_MAPH32
.endif
.if TEXT_MAP_H == 64
_TEXT_MH    = LAYER_MAPH64
.endif
.if TEXT_MAP_H == 128
_TEXT_MH    = LAYER_MAPH128
.endif
.ifndef _TEXT_MW
.error "TEXT_MAP_W must be 32, 64 or 128"
.endif
.ifndef _TEXT_MH
.error "TEXT_MAP_H must be 32, 64 or 128"
.endif
.if (TEXT_COLS > TEXT_MAP_W) || (TEXT_ROWS > TEXT_MAP_H)
.error "TEXT_COLS and TEXT_ROWS must fit in the map"
.endif
.if TEXT_LAYER > 2
.error "TEXT_LAYER must be 0, 1 or 2"
.endif
.if (TEXT_MAP & 1) || (TEXT_FONT & 3)
.error "TEXT_MAP must be even, and TEXT_FONT a multiple of 4"
.endif

_TEXT_REGS  = L0_CTRL + (LAYER_STRIDE * TEXT_LAYER)
_TEXT_SIZE  = TEXT_MAP_W * TEXT_MAP_H * 2
