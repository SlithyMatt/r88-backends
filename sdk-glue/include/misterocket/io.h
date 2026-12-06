/* Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
 * sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
 */
#ifndef MISTEROCKET_IO_H
#define MISTEROCKET_IO_H

#include <stdint.h>

/* An I/O register, as a variable: MR_IO8(VID_CTRL) |= 1; */
#define MR_IO8(addr)  (*(volatile uint8_t *)(addr))
#define MR_IO16(addr) (*(volatile uint16_t *)(addr))

/* --------------------------------------------------------------------------- */
/* MMU: slot n ($n000 * 2) page number, low byte at MMU_SLOTn, high at +1 */
/* --------------------------------------------------------------------------- */
#define MMU_SLOT0        0xFE00          /* $0000-$1FFF */
#define MMU_SLOT1        0xFE02          /* $2000-$3FFF */
#define MMU_SLOT2        0xFE04          /* $4000-$5FFF */
#define MMU_SLOT3        0xFE06          /* $6000-$7FFF */
#define MMU_SLOT4        0xFE08          /* $8000-$9FFF */
#define MMU_SLOT5        0xFE0A          /* $A000-$BFFF */
#define MMU_SLOT6        0xFE0C          /* $C000-$DFFF */
#define MMU_SLOT7        0xFE0E          /* $E000-$FFFF (I/O page $FE00-$FEFF always on top) */

/* Page numbers */
#define PAGE_SDRAM       0x0000          /* + n: SDRAM bytes n*$2000 to n*$2000+$1FFF ($0000-$0FFF) */
#define PAGE_VRAM        0x8000          /* + n: VRAM bytes n*$2000 to n*$2000+$1FFF (n = 0-15) */
#define PAGE_SAVE        0x8100          /* + n: Save RAM bytes n*$2000 to n*$2000+$1FFF (n = 0-3) */
#define PAGE_VDP_TABLES  0x8200          /* sprites 0-127 at offset $000, palette at $400 (4 bytes per entry: R, G, B, -) */
#define PAGE_SPRITES     0x8201          /* all 512 sprites, at offset 8 * n */
#define PAGE_DISK        0x8300          /* + n: data disk buffer bytes n*$2000 to n*$2000+$1FFF (n = 0-1) */

/* --------------------------------------------------------------------------- */
/* System */
/* --------------------------------------------------------------------------- */
#define SYS_ID           0xFE10          /* reads $52 ('R') */
#define SYS_VER          0xFE11
#define FRAME_L          0xFE12          /* reading latches FRAME_H */
#define FRAME_H          0xFE13
#define RANDOM           0xFE14
#define LOAD_SIZE        0xFE15          /* 3 bytes, low first */
#define IRQ_STATUS       0xFE18
#define IRQ_ENABLE       0xFE19
#define NMI_CTRL         0xFE1A          /* bit 0: run the NMI timer */
#define NMI_PERIOD       0xFE1B          /* 3 bytes, low first: microseconds between NMIs */

#define IRQ_FRAME        0x01            /* write 1 to IRQ_STATUS to clear */
#define IRQ_KEYBOARD     0x02            /* set while the keyboard FIFO has data */
#define IRQ_RASTER       0x04            /* write 1 to IRQ_STATUS to clear */
#define IRQ_PCM          0x08            /* set while PCM_END is non-zero */
#define IRQ_FM           0x10            /* set while a YM2151 timer flag is set (enabled in its register $14) */
#define IRQ_DMA          0x20            /* DMA channel 0 done; write 1 to IRQ_STATUS to clear */
#define IRQ_DMA0         IRQ_DMA
#define IRQ_DMA1         0x40            /* DMA channel 1 done; write 1 to IRQ_STATUS to clear */
#define IRQ_DISK         0x80            /* a data disk command ended; write 1 to IRQ_STATUS to clear */

/* --------------------------------------------------------------------------- */
/* DMA: addresses are a 13-bit offset and a page, as in the MMU. Channel 0's */
/* registers; channel 1 has the same ones at DMA1_ (the same + $80). */
/* --------------------------------------------------------------------------- */
#define DMA_SRC          0xFE20          /* 2 bytes, source offset ($0000-$1FFF) */
#define DMA_SRC_PAGE     0xFE22          /* 2 bytes, source page */
#define DMA_DST          0xFE24          /* 2 bytes, destination offset */
#define DMA_DST_PAGE     0xFE26          /* 2 bytes, destination page */
#define DMA_SRC_STEP     0xFE28          /* 2 bytes, signed, added to the source per byte (1 at reset) */
#define DMA_DST_STEP     0xFE2A          /* 2 bytes, signed, added to the destination per byte (1 at reset) */
#define DMA_LEN          0xFE2C          /* 3 bytes, low first: bytes to move */
#define DMA_FILL         0xFE2F          /* the byte written in fill mode */
#define DMA_CTRL         0xFE30          /* bit 0: fill, bit 1: start at the next vertical blank */
#define DMA_START        0xFE31          /* write 1: start, 0: stop; read: bit 7 busy, bit 6 waiting for vblank */

#define DMA1             0x80            /* add to a channel 0 register for channel 1's */
#define DMA1_SRC         (DMA_SRC + DMA1)
#define DMA1_SRC_PAGE    (DMA_SRC_PAGE + DMA1)
#define DMA1_DST         (DMA_DST + DMA1)
#define DMA1_DST_PAGE    (DMA_DST_PAGE + DMA1)
#define DMA1_SRC_STEP    (DMA_SRC_STEP + DMA1)
#define DMA1_DST_STEP    (DMA_DST_STEP + DMA1)
#define DMA1_LEN         (DMA_LEN + DMA1)
#define DMA1_FILL        (DMA_FILL + DMA1)
#define DMA1_CTRL        (DMA_CTRL + DMA1)
#define DMA1_START       (DMA_START + DMA1)

#define DMA_FILL_MODE    0x01            /* DMA_CTRL */
#define DMA_ON_VBLANK    0x02
#define DMA_BUSY         0x80            /* DMA_START */
#define DMA_WAITING      0x40

/* --------------------------------------------------------------------------- */
/* Video */
/* --------------------------------------------------------------------------- */
#define VID_CTRL         0xFE40          /* bits 0-2: layers 0-2 on, 3: sprites on, 7: 640x480 */
#define VID_BACKDROP     0xFE41
#define VID_LINE         0xFE45          /* 2 bytes, current line */
#define VID_STATUS       0xFE47          /* bits: 0 vblank, 1 sprite overflow, 2 sprite collision, 3 640x480 */
#define VID_IRQ_LINE     0xFE48          /* 2 bytes, line of the raster interrupt */
#define SPR_BASE         0xFE4A          /* 2 bytes: the first sprite table entry scanned (0-511) */
#define SPR_COUNT        0xFE4C          /* 2 bytes: entries scanned (128 at reset, up to 512) */

#define VID_L0           0x01            /* VID_CTRL */
#define VID_L1           0x02
#define VID_L2           0x04
#define VID_SPRITES      0x08
#define VID_HIRES        0x80

/* Layer n registers at L0_xxx + LAYER_STRIDE * n */
#define LAYER_STRIDE     0x10
#define L0_CTRL          0xFE50          /* bits 1-0 depth, 2 bitmap, 3 16x16 tiles, 5-4 map width, 7-6 map height */
#define L0_OPT           0xFE51          /* bits 3-0 bitmap palette offset, 4 line scroll table on */
#define L0_MAP           0xFE52          /* 3 bytes, VRAM address of the tile map or bitmap */
#define L0_TILES         0xFE55          /* 3 bytes, VRAM address of the tile graphics */
#define L0_HSCROLL       0xFE58          /* 2 bytes */
#define L0_VSCROLL       0xFE5A          /* 2 bytes */
#define L0_LSCROLL       0xFE5C          /* 3 bytes, VRAM address of the line scroll table */
#define L1_CTRL          0xFE60
#define L2_CTRL          0xFE70

#define LAYER_1BPP       0x00            /* Ln_CTRL */
#define LAYER_2BPP       0x01
#define LAYER_4BPP       0x02
#define LAYER_8BPP       0x03
#define LAYER_BITMAP     0x04
#define LAYER_TILE16     0x08
#define LAYER_MAPW32     0x00
#define LAYER_MAPW64     0x10
#define LAYER_MAPW128    0x20
#define LAYER_MAPH32     0x00
#define LAYER_MAPH64     0x40
#define LAYER_MAPH128    0x80
#define LAYER_LSCROLL    0x10            /* Ln_OPT */

/* Sprite table: page PAGE_SPRITES, offset 8 * n for sprite n (0-511); sprites */
/* 0-127 also at page PAGE_VDP_TABLES, offset 8 * n */
#define SPR_X            0               /* 2 bytes, 10 bits */
#define SPR_Y            2               /* 2 bytes, 10 bits */
#define SPR_GFX          4               /* 2 bytes, VRAM address / 32 (12 bits) */
#define SPR_ATTR         6               /* bits 1-0 width, 3-2 height, 4 8 bpp, 5 H flip, 6 V flip */
#define SPR_PAL          7               /* bits 3-0 palette offset, 5-4 priority, 7 on */

#define SPR_W8           0x00            /* SPR_ATTR */
#define SPR_W16          0x01
#define SPR_W32          0x02
#define SPR_W64          0x03
#define SPR_H8           0x00
#define SPR_H16          0x04
#define SPR_H32          0x08
#define SPR_H64          0x0C
#define SPR_8BPP         0x10
#define SPR_HFLIP        0x20
#define SPR_VFLIP        0x40
#define SPR_BEHIND       0x00            /* SPR_PAL priority: behind layer 0 */
#define SPR_ABOVE_L0     0x10            /* between layers 0 and 1 */
#define SPR_ABOVE_L1     0x20            /* between layers 1 and 2 */
#define SPR_FRONT        0x30            /* in front of all layers */
#define SPR_ON           0x80

#define SCREEN_WIDTH     320
#define SCREEN_HEIGHT    240

/* --------------------------------------------------------------------------- */
/* Audio */
/* --------------------------------------------------------------------------- */
#define PSG_SEL          0xFE80          /* voice for the next five registers (0-15) */
#define PSG_FREQ         0xFE81          /* 2 bytes; plays at frequency * 0.745 Hz (A440 = 590) */
#define PSG_VOL          0xFE83          /* bits 5-0 volume, 6 left on, 7 right on */
#define PSG_WAVE         0xFE84
#define PSG_WIDTH        0xFE85          /* pulse width ($80 = square) */
#define MIX_PSG          0xFE88          /* group volumes ($FF = full) */
#define MIX_FM           0xFE89
#define MIX_PCM          0xFE8A
#define FM_ADDR          0xFE8C          /* YM2151 register number */
#define FM_STATUS        0xFE8C          /* read: bit 7 busy, bits 1-0 timer flags */
#define FM_DATA          0xFE8D          /* YM2151 register data */
#define PCM_SEL          0xFE90          /* channel for the next registers (0-7) */
#define PCM_START        0xFE91          /* 3 bytes, SDRAM byte address */
#define PCM_LEN          0xFE94          /* 3 bytes, length in samples */
#define PCM_LOOP         0xFE97          /* 3 bytes, sample to loop back to */
#define PCM_PITCH        0xFE9A          /* 2 bytes, 4.12 step per output sample ($1000 = 48828 Hz) */
#define PCM_VOL_L        0xFE9C
#define PCM_VOL_R        0xFE9D
#define PCM_CTRL         0xFE9E
#define PCM_END          0xFE9F          /* bit n: channel n ended (write 1 to clear) */

#define PSG_LEFT         0x40            /* PSG_VOL */
#define PSG_RIGHT        0x80
#define WAVE_PULSE       0               /* PSG_WAVE */
#define WAVE_SAW         1
#define WAVE_TRIANGLE    2
#define WAVE_NOISE       3
#define FM_BUSY          0x80            /* FM_STATUS */
#define PCM_PLAY         0x01            /* PCM_CTRL */
#define PCM_REPEAT       0x02            /* loop from PCM_LOOP at the end */
#define PCM_16BIT        0x04

/* --------------------------------------------------------------------------- */
/* Input */
/* --------------------------------------------------------------------------- */
#define JOY0_L           0xFEC0          /* player n at JOY0_L + 4n */
#define JOY0_H           0xFEC1
#define JOY0_AX          0xFEC2
#define JOY0_AY          0xFEC3
#define KBD_DATA         0xFED8
#define KBD_STATUS       0xFED9
#define MOUSE_X          0xFEDA          /* 2 bytes, signed: movement right since the last read of MOUSE_X */
#define MOUSE_Y          0xFEDC          /* 2 bytes, signed: movement down since the last read of MOUSE_Y */
#define MOUSE_BTN        0xFEDE          /* bit 0 left, 1 right, 2 middle */
#define MOUSE_WHEEL      0xFEDF          /* signed: wheel movement since the last read */

#define JOY_RIGHT        0x01            /* JOYn_L */
#define JOY_LEFT         0x02
#define JOY_DOWN         0x04
#define JOY_UP           0x08
#define JOY_A            0x10
#define JOY_B            0x20
#define JOY_X            0x40
#define JOY_Y            0x80
#define JOY_L            0x01            /* JOYn_H */
#define JOY_R            0x02
#define JOY_SELECT       0x04
#define JOY_START        0x08

/* --------------------------------------------------------------------------- */
/* Data disk: the file mounted with Mount Data, in 512-byte blocks, through a */
/* 16 KB buffer at pages PAGE_DISK and PAGE_DISK+1 (32 blocks) */
/* --------------------------------------------------------------------------- */
#define DISK_LBA         0xFEE0          /* 4 bytes, low first: block number in the file */
#define DISK_BUF         0xFEE4          /* buffer block (0-31) */
#define DISK_COUNT       0xFEE5          /* blocks to transfer (0-255; the buffer block wraps) */
#define DISK_CMD         0xFEE6          /* write DISK_READ or DISK_WRITE; read: bit 7 busy, bit 6 error */
#define DISK_STATUS      0xFEE7          /* bit 0 mounted, bit 1 read-only */
#define DISK_SIZE        0xFEE8          /* 4 bytes, low first: the file's size in blocks */

#define DISK_READ        1               /* DISK_CMD */
#define DISK_WRITE       2
#define DISK_BUSY        0x80
#define DISK_ERROR       0x40
#define DISK_MOUNTED     0x01            /* DISK_STATUS */
#define DISK_READONLY    0x02

/* --------------------------------------------------------------------------- */
/* CPU vectors (RAM in slot 7; a program writes its own) */
/* --------------------------------------------------------------------------- */
#define VEC_IRQ          0xFFFA
#define VEC_NMI          0xFFFC
#define VEC_RESET        0xFFFE          /* used by the RST instruction; power-on/reset starts at $0000 */

#endif
