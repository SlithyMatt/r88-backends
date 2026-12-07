/* Far data access (DESIGN.md 7.3): what the compiler calls for a load or
   store through a __far pointer, a 32-bit linear address (page * $2000 +
   offset). Each maps the page into the data window, slot 6, accesses it,
   and puts the window's page back, so they nest with the SDK's routines
   and are safe in interrupt handlers.

   MiSTeRocket only for now: the Rocket88 Computer's window is elsewhere
   (DESIGN.md 7.4). */

typedef unsigned char u8;
typedef unsigned int u16;
typedef unsigned long u32;

#define MMU_SLOT6 (*(volatile u16 *)0xFE0C)
#define WINDOW 0xC000u

static volatile u8 *map(u32 a) {
  MMU_SLOT6 = (u16)(a >> 13);
  return (volatile u8 *)(WINDOW | ((u16)a & 0x1FFFu));
}

u8 __far_read8(u32 a) {
  u16 old = MMU_SLOT6;
  u8 v = *map(a);
  MMU_SLOT6 = old;
  return v;
}

void __far_write8(u32 a, u8 v) {
  u16 old = MMU_SLOT6;
  *map(a) = v;
  MMU_SLOT6 = old;
}

/* Wider values a byte at a time, as they may straddle a page boundary */
u16 __far_read16(u32 a) {
  return __far_read8(a) | (u16)__far_read8(a + 1) << 8;
}

u32 __far_read32(u32 a) {
  return __far_read16(a) | (u32)__far_read16(a + 2) << 16;
}

void __far_write16(u32 a, u16 v) {
  __far_write8(a, (u8)v);
  __far_write8(a + 1, (u8)(v >> 8));
}

void __far_write32(u32 a, u32 v) {
  __far_write16(a, (u16)v);
  __far_write16(a + 2, (u16)(v >> 16));
}
