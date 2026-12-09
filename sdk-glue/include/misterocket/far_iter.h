#ifndef MISTEROCKET_FAR_ITER_H
#define MISTEROCKET_FAR_ITER_H

#include <stdint.h>
#include <misterocket/io.h>

/* Keep slot 6 mapped until end; nested far helpers save and restore it. */
typedef struct {
    uint16_t address;
    uint16_t page;
    uint16_t saved_page;
} r88_far_iter_t;

static inline void r88_far_iter_begin(r88_far_iter_t *iter, uint32_t address)
{
    iter->saved_page = MR_IO16(MMU_SLOT6);
    iter->page = (uint16_t)(address >> 13);
    iter->address = (uint16_t)(0xC000u | (address & 0x1FFFu));
    MR_IO16(MMU_SLOT6) = iter->page;
}

static inline uint8_t r88_far_iter_read8(r88_far_iter_t *iter)
{
    uint8_t value = MR_IO8(iter->address);
    if (iter->address == 0xDFFFu) {
        iter->address = 0xC000u;
        iter->page++;
        MR_IO16(MMU_SLOT6) = iter->page;
    } else {
        iter->address++;
    }
    return value;
}

static inline void r88_far_iter_write8(r88_far_iter_t *iter, uint8_t value)
{
    MR_IO8(iter->address) = value;
    if (iter->address == 0xDFFFu) {
        iter->address = 0xC000u;
        iter->page++;
        MR_IO16(MMU_SLOT6) = iter->page;
    } else {
        iter->address++;
    }
}

static inline void r88_far_iter_end(r88_far_iter_t *iter)
{
    MR_IO16(MMU_SLOT6) = iter->saved_page;
}

#endif
