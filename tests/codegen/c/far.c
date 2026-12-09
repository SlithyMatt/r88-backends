/* __far data: constants and variables at linear addresses past the first
   64 KB (.far.rodata, .far.data), reached through 32-bit far pointers.
   main returns 0, or the number of the first check that failed. */

#include <misterocket/far_iter.h>

typedef unsigned char u8;
typedef unsigned int u16;
typedef unsigned long u32;

__far const u8 table[16] = {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16};
__far const u16 words[4] = {1000, 2000, 3000, 4000};
__far const u32 big = 0x12345678ul;
__far u16 counter = 5;
__far u8 buf[8];
/* Bigger than a page, so a page boundary falls inside it, wherever the
   compiler and linker put it */
__far u8 span[0x2002];

static int failed;
#define CHECK(n, cond)                                                         \
  do {                                                                         \
    if (!(cond) && !failed)                                                    \
      failed = (n);                                                            \
  } while (0)

u16 sum(const __far u8 *p, u8 n) {
  u16 s = 0;
  while (n--)
    s += *p++;
  return s;
}

static u16 sum_iter(const __far u8 *p, u16 n) {
  r88_far_iter_t iter;
  u16 s = 0;
  r88_far_iter_begin(&iter, (u32)p);
  while (n--)
    s += r88_far_iter_read8(&iter);
  r88_far_iter_end(&iter);
  return s;
}

const __far u16 *pick(int i) { return &words[i]; }

int main(void) {
  volatile int three = 3;
  CHECK(1, (u32)table >= 0x10000ul);
  CHECK(2, table[0] == 1 && table[three] == 4 && table[15] == 16);
  CHECK(3, sum(table, 16) == 136);
  CHECK(4, words[three] == 4000 && *pick(1) == 2000);
  CHECK(5, big == 0x12345678ul);
  counter += 10;
  CHECK(6, counter == 15);
  for (u8 i = 0; i < 8; i++)
    buf[i] = i * 3;
  CHECK(7, buf[7] == 21 && sum(buf, 8) == 84);
  const __far u8 *p = table;
  p += three;
  CHECK(8, *p == 4 && p - table == 3 && p != table);
  /* A word that straddles two pages: written and read a byte at a time */
  u32 edge = (((u32)span + 0x2000) & ~0x1FFFul) - 1;
  __far u16 *w = (__far u16 *)edge;
  *w = 0xBEEF;
  CHECK(9, (edge & 0x1FFF) == 0x1FFF && *w == 0xBEEF &&
               span[edge - (u32)span] == 0xEF && span[edge + 1 - (u32)span] == 0xBE);
  /* Each access puts the data window's page back as it found it, even
     after a value that straddles two pages */
  volatile u16 *slot6 = (volatile u16 *)0xFE0C;
  u16 page = *slot6;
  CHECK(11, sum_iter((const __far u8 *)edge, 2) == 0x1AD);
  r88_far_iter_t iter;
  r88_far_iter_begin(&iter, edge);
  r88_far_iter_write8(&iter, 0xDE);
  r88_far_iter_write8(&iter, 0xAD);
  r88_far_iter_end(&iter);
  CHECK(12, *slot6 == page && *w == 0xADDE);
  r88_far_iter_t outer, inner;
  r88_far_iter_begin(&outer, (u32)table);
  u8 first = r88_far_iter_read8(&outer);
  u8 helper = *(const __far u8 *)edge;
  r88_far_iter_begin(&inner, edge);
  u8 nested = r88_far_iter_read8(&inner);
  r88_far_iter_end(&inner);
  u8 second = r88_far_iter_read8(&outer);
  r88_far_iter_end(&outer);
  CHECK(13, first == 1 && helper == 0xDE && nested == 0xDE &&
               second == 2 && *slot6 == page);
  __far u32 *l = (__far u32 *)(edge - 1);
  *l = 0x01020304ul;
  CHECK(10, *slot6 == page && *l == 0x01020304ul && *slot6 == page &&
                table[three] == 4 && *slot6 == page);
  return failed;
}
