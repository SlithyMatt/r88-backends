/* vram_write_at and vram_fill_at reach all 256 KB of VRAM: what they put at
 * 0x30000 reads back there, and leaves 0x10000 alone. */
#include <stdio.h>
#include <string.h>
#include <misterocket/sdk.h>

static char low[8], high[8];

static void read_vram(uint32_t vram, char *dst)
{
    uint16_t a = (uint16_t)dst;

    /* (CPU addresses are SDRAM pages 0-7 at the start of a program) */
    phys_copy(a >> 13, a & 0x1FFF, PAGE_VRAM + (uint16_t)(vram >> 13),
              (uint16_t)vram & 0x1FFF, 8);
}

int main(void)
{
    vram_write_at(0x10000, "ABCDEFG", 8);
    vram_write_at(0x30000, "0123456", 8);
    vram_fill_at(0x30002, 2, 'w');
    read_vram(0x10000, low);
    read_vram(0x30000, high);
    printf("%s %s\n", low, high);
    return 0;
}
