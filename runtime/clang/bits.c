/* For Clang only (GCC has libgcc's): shifts of 32 and 64 bits by a
   variable count, and counting leading zeros, which Clang calls rather
   than doing them inline, under their libgcc names. The count is an int,
   as libgcc's shift_count_type is a word.

   Shifts by a constant are inline, so these shift by whole bytes, then by
   single bits: a shift by a variable count here would be a call to
   itself. */

typedef int s16;
typedef unsigned long u32;
typedef long s32;
typedef unsigned long long u64;
typedef long long s64;

#define SHIFT(name, T, OP)                                                     \
  T name(T a, s16 n) {                                                         \
    while (n >= 8) {                                                           \
      a = a OP 8;                                                              \
      n -= 8;                                                                  \
    }                                                                          \
    while (n > 0) {                                                            \
      a = a OP 1;                                                              \
      n--;                                                                     \
    }                                                                          \
    return a;                                                                  \
  }

SHIFT(__ashlsi3, u32, <<)
SHIFT(__lshrsi3, u32, >>)
SHIFT(__ashrsi3, s32, >>)
SHIFT(__ashldi3, u64, <<)
SHIFT(__lshrdi3, u64, >>)
SHIFT(__ashrdi3, s64, >>)

/* Leading zeros; undefined for 0 (32 here) */
s16 __clzsi2(u32 a) {
  s16 n = 0;
  if (!a)
    return 32;
  if (!(a & 0xFFFF0000ul)) {
    n += 16;
    a <<= 16;
  }
  if (!(a & 0xFF000000ul)) {
    n += 8;
    a <<= 8;
  }
  while (!(a & 0x80000000ul)) {
    n++;
    a <<= 1;
  }
  return n;
}

s16 __clzdi2(u64 a) {
  u32 hi = (u32)(a >> 32);
  return hi ? __clzsi2(hi) : 32 + __clzsi2((u32)a);
}
