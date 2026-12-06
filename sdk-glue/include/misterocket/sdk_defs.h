/* Generated from the MiSTeRocket SDK (misterocket 5c7817e, sdk) by
 * sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
 */
#ifndef MISTEROCKET_SDK_DEFS_H
#define MISTEROCKET_SDK_DEFS_H

#include <stdint.h>
#include <misterocket/io.h>

/* The settings below are the ones libmisterocket.a was built with. A
 * program that builds its own copy with other settings (as --defsym
 * NAME=value) must define the same ones here, with -DNAME=value. */

/* ---- sdk.inc */
/* --------------------------------------------------------------------------- */
/* Settings */
/* --------------------------------------------------------------------------- */
#ifndef SDK_STACK
#define SDK_STACK        0xFE00
#endif
#ifndef SDK_RAM
#define SDK_RAM          0xE000
#endif
#ifndef SDK_WINDOW_SLOT
#define SDK_WINDOW_SLOT  6
#endif
#ifndef SDK_IRQ_SAVE
#define SDK_IRQ_SAVE     1
#endif

#define SDK_WINDOW       (SDK_WINDOW_SLOT << 13) /* CPU address of the window */
#define SDK_WINDOW_MMU   (MMU_SLOT0 + (2 * SDK_WINDOW_SLOT))

/* --------------------------------------------------------------------------- */
/* Values */
/* --------------------------------------------------------------------------- */
/* IRQ_STATUS bit numbers, for irq_set */
#define IRQB_FRAME       0
#define IRQB_KEYBOARD    1
#define IRQB_RASTER      2
#define IRQB_PCM         3
#define IRQB_FM          4
#define IRQB_DMA0        5
#define IRQB_DMA1        6
#define IRQB_DISK        7

/* kbd_mods */
#define KMOD_SHIFT       0x01
#define KMOD_CTRL        0x02
#define KMOD_ALT         0x04
#define KMOD_CAPS        0x08            /* Caps Lock is on */

/* Keys from key_get that aren't characters */
#define KEY_BACKSPACE    8
#define KEY_TAB          9
#define KEY_ENTER        13
#define KEY_ESC          27
#define KEY_UP           0x80
#define KEY_DOWN         0x81
#define KEY_LEFT         0x82
#define KEY_RIGHT        0x83
#define KEY_HOME         0x84
#define KEY_END          0x85
#define KEY_PGUP         0x86
#define KEY_PGDN         0x87
#define KEY_INSERT       0x88
#define KEY_DELETE       0x89
#define KEY_F1           0x91
#define KEY_F2           0x92
#define KEY_F3           0x93
#define KEY_F4           0x94
#define KEY_F5           0x95
#define KEY_F6           0x96
#define KEY_F7           0x97
#define KEY_F8           0x98
#define KEY_F9           0x99
#define KEY_F10          0x9A
#define KEY_F11          0x9B
#define KEY_F12          0x9C

/* ---- text.asm */
#ifndef TEXT_LAYER
#define TEXT_LAYER       2
#endif
#ifndef TEXT_MAP
#define TEXT_MAP         0x1F000
#endif
#ifndef TEXT_FONT
#define TEXT_FONT        0x1EC00
#endif
#ifndef TEXT_MAP_W
#define TEXT_MAP_W       64
#endif
#ifndef TEXT_MAP_H
#define TEXT_MAP_H       32
#endif
#ifndef TEXT_COLS
#define TEXT_COLS        40
#endif
#ifndef TEXT_ROWS
#define TEXT_ROWS        30
#endif

/* ---- The SDK's workspace ($FF00-$FFF9): variables a program may use */
extern void (*irq_handlers[8])(void);               /* $FF20 */
extern void (*nmi_handler)(void);                   /* $FF30 */
extern volatile uint16_t frames;                    /* $FF32 */
extern uint16_t seed;                               /* $FF35 */
extern uint8_t joy_held[12];                        /* $FF37 */
extern uint8_t joy_pressed[12];                     /* $FF43 */
extern uint8_t joy_released[12];                    /* $FF4F */
extern uint16_t mouse_x;                            /* $FF5B */
extern uint16_t mouse_y;                            /* $FF5D */
extern uint8_t mouse_btn;                           /* $FF5F */
extern uint8_t mouse_pressed;                       /* $FF60 */
extern int8_t mouse_wheel;                          /* $FF61 */
extern int16_t mouse_dx;                            /* $FF62 */
extern int16_t mouse_dy;                            /* $FF64 */
extern uint8_t kbd_mods;                            /* $FF66 */
extern uint8_t key_presses;                         /* $FF67 */
extern uint8_t text_col;                            /* $FFA3 */
extern uint8_t text_row;                            /* $FFA4 */
extern uint8_t text_color;                          /* $FFA5 */

#endif
