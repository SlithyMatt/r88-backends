/* MiSTeRocket SDK for C: the routines of libmisterocket.a
 *
 * The SDK's calling convention is the Rocket88 C ABI (docs/DESIGN.md,
 * section 6.3), so C calls the SDK's routines directly: each prototype
 * below puts its arguments where the routine expects them. Arguments take,
 * in order, the first free place that fits: A (8-bit only), then BC, DD,
 * EE, R0-R7 (16 bits each; an 8-bit argument uses the low byte, so C for
 * BC). The comment after each prototype shows where they go.
 *
 * Routines that report failure in the carry flag are called through
 * wrappers that return a bool (true for success), since C can't see the
 * flags: disk_read_ok, disk_write_ok, disk_wait_ok, save_check_ok. div8's
 * results come back through div8_qr.
 *
 * The constants (IRQB_..., KEY_..., registers) and the workspace variables
 * (frames, joy_held, ...) are in <misterocket/sdk_defs.h> and
 * <misterocket/io.h>, generated from the SDK. sdk-glue/API.md in
 * r88-backends (a PDF in the SDK package) says what each routine does.
 *
 * Interrupt handlers installed with irq_set and nmi_start are ordinary C
 * functions: the SDK's dispatcher saves what the CPU doesn't.
 */
#ifndef MISTEROCKET_SDK_H
#define MISTEROCKET_SDK_H

#include <stdbool.h>
#include <stdint.h>
#include <misterocket/sdk_defs.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void (*sdk_handler_t)(void);

/* ---- Startup and interrupts (start.asm) */
void irq_set(uint8_t bit, sdk_handler_t handler);       /* A, BC */
void nmi_start(sdk_handler_t handler,
               uint16_t interval_low, uint8_t interval_high); /* BC, DD, A */
void nmi_stop(void);
void wait_frame(void);
void wait_frames(uint8_t frames);                       /* A */

/* nmi_start with the interval in microseconds as one number (up to 2^24-1) */
static inline void nmi_start_us(sdk_handler_t handler, uint32_t us)
{
    nmi_start(handler, (uint16_t)us, (uint8_t)(us >> 16));
}

/* ---- Arithmetic (math.asm), all unsigned */
typedef struct { uint8_t quot, rem; } div8_t;
typedef struct { uint16_t quot, rem; } div16_t;

uint16_t mul8(uint8_t a, uint8_t b);                    /* A, C -> BC */
uint32_t mul16(uint16_t a, uint16_t b);                 /* BC, DD -> BC:DD */
div8_t div8_qr(uint8_t n, uint8_t d);                   /* A, C -> C, B (wrapper) */
div16_t div16(uint16_t n, uint16_t d);                  /* BC, DD -> BC, DD */
uint16_t sdk_rand(void);                                /* -> BC */
uint8_t rand_below(uint8_t n);                          /* A -> A */
/* With a divisor of 0, div8_qr and div16 give quot = n, rem = 0. */

/* ---- Memory, by DMA channel 0 (mem.asm) */
void mem_copy(void *dst, const void *src, uint16_t len);  /* BC, DD, EE */
void mem_fill(void *dst, uint8_t value, uint16_t len);    /* BC, A, DD */
void vram_write(uint8_t addr_high, uint16_t addr,
                const void *src, uint16_t len);            /* A, BC, DD, EE */
void vram_fill(uint8_t addr_high, uint16_t addr,
               uint16_t len, uint8_t value);               /* A, BC, DD, EE */
void phys_copy(uint16_t dst_page, uint16_t dst_offset,
               uint16_t src_page, uint16_t src_offset,
               uint16_t len);                              /* BC, DD, EE, R0, R1 */
void phys_fill(uint16_t page, uint16_t offset,
               uint8_t value, uint16_t len);               /* BC, DD, A, EE */
void dma_wait(void);

/* vram_write and vram_fill with an 18-bit VRAM address as one number (the
 * functions above take its bits 17-16 as addr_high) */
static inline void vram_write_at(uint32_t vram, const void *src, uint16_t len)
{
    vram_write((uint8_t)(vram >> 16), (uint16_t)vram, src, len);
}
static inline void vram_fill_at(uint32_t vram, uint16_t len, uint8_t value)
{
    vram_fill((uint8_t)(vram >> 16), (uint16_t)vram, len, value);
}

/* ---- Text (text.asm) */
void text_init(void);
void text_clear(void);
void text_at(uint8_t col, uint8_t row);                 /* A, C */
void text_set_color(uint8_t palette_offset);            /* A */
void text_putc(char c);                                 /* A */
void text_print(const char *s);                         /* BC */
void text_dec16(uint16_t n);                            /* BC */
void text_dec16w(uint16_t n, uint8_t width);            /* BC, A */
void text_dec8(uint8_t n);                              /* A */
void text_hex16(uint16_t n);                            /* BC */
void text_hex8(uint8_t n);                              /* A */

/* ---- Input (input.asm) */
void input_update(void);
uint8_t key_get(void);                                  /* -> A */
bool key_held(uint8_t scan_code, bool extended);        /* A, C -> A */

/* ---- Video (video.asm) */
void vid_hires(bool hires);                             /* A */
void layer_on(uint8_t layer);                           /* A */
void layer_off(uint8_t layer);                          /* A */
void sprites_on(void);
void sprites_off(void);
void layer_set(uint8_t layer, const uint8_t regs[15]);  /* A, BC */
void layer_scroll(uint8_t layer, uint16_t h, uint16_t v); /* A, BC, DD */
void pal_set(uint8_t index, const uint8_t rgb[3]);      /* A, BC */
void pal_load(uint8_t first, const uint8_t *rgb, uint16_t count); /* A, BC, DD */
/* attr and pal are bytes, declared 16-bit: the ABI would put a uint8_t attr
   in A, but the routine takes it in R1 */
void spr_set(uint16_t sprite, uint16_t x, uint16_t y, uint16_t gfx,
             uint16_t attr, uint16_t pal);              /* BC, DD, EE, R0, R1, R2 */
void spr_move(uint16_t sprite, uint16_t x, uint16_t y); /* BC, DD, EE */
void spr_hide(uint16_t sprite);                         /* BC */
void spr_hide_all(void);

/* ---- Sound (sound.asm) */
void fm_write(uint8_t reg, uint8_t value);              /* A, C */
void fm_patch(uint8_t channel, const uint8_t *patch);   /* A, BC */
void fm_note(uint8_t channel, uint8_t key_code);        /* A, C */
void fm_off(uint8_t channel);                           /* A */
uint8_t fm_kc(uint8_t midi_note);                       /* A -> A */
void psg_set(uint8_t voice, uint16_t freq, uint8_t vol,
             uint8_t wave, uint8_t width);              /* A, BC, DD, EE, R0 */
void psg_freq(uint8_t voice, uint16_t freq);            /* A, BC */
void psg_off(uint8_t voice);                            /* A */
uint16_t psg_note(uint8_t midi_note);                   /* A -> BC */
void pcm_play(uint8_t channel, const uint8_t params[14]); /* A, BC */
void pcm_stop(uint8_t channel);                         /* A */

/* ---- Data disk (disk.asm), through the wrappers */
bool disk_read_ok(uint8_t blocks, uint32_t first_block,
                  uint8_t buffer_block);                /* A, BC:DD, EE */
bool disk_write_ok(uint8_t blocks, uint32_t first_block,
                   uint8_t buffer_block);               /* A, BC:DD, EE */
bool disk_wait_ok(void);

/* ---- Save RAM (save.asm) */
bool save_check_ok(const uint8_t signature[4]);         /* BC (wrapper) */
void save_format(const uint8_t signature[4]);           /* BC */
void save_read(void *dst, uint16_t offset, uint16_t len); /* BC, DD, EE */
void save_write(uint16_t offset, const void *src, uint16_t len); /* BC, DD, EE */

#ifdef __cplusplus
}
#endif

#endif
