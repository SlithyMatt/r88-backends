/* For Clang only (GCC has libgcc's): shifts of 32 and 64 bits by a
   variable count, and counting leading zeros, which Clang calls rather
   than doing them inline, under their libgcc names. The count is an int,
   as libgcc's shift_count_type is a word.

   Shifts by whole bytes are inline, and other constant shifts are calls
   to these, so these shift by whole bytes, then a bit at a time over the
   bytes, with 8-bit shifts. */

typedef int s16;
typedef unsigned char u8;
typedef unsigned long u32;
typedef long s32;
typedef unsigned long long u64;
typedef long long s64;

#define SHIFT(name, T, OP, LEFT, SIGNED)                                       \
  T name(T a, s16 n) {                                                         \
    union {                                                                    \
      T v;                                                                     \
      u8 b[sizeof(T)];                                                         \
    } u;                                                                       \
    while (n >= 8) {                                                           \
      a = a OP 8;                                                              \
      n -= 8;                                                                  \
    }                                                                          \
    u.v = a;                                                                   \
    while (n > 0) {                                                            \
      u8 c, t;                                                                 \
      int i;                                                                   \
      if (LEFT) {                                                              \
        c = 0;                                                                 \
        for (i = 0; i < (int)sizeof(T); i++) {                                 \
          t = u.b[i];                                                          \
          u.b[i] = (u8)(t << 1) | c;                                           \
          c = t >> 7;                                                          \
        }                                                                      \
      } else {                                                                 \
        c = SIGNED ? u.b[sizeof(T) - 1] & 0x80 : 0;                            \
        for (i = sizeof(T) - 1; i >= 0; i--) {                                 \
          t = u.b[i];                                                          \
          u.b[i] = (t >> 1) | c;                                               \
          c = (u8)(t << 7);                                                    \
        }                                                                      \
      }                                                                        \
      n--;                                                                     \
    }                                                                          \
    return u.v;                                                                \
  }

SHIFT(__ashlsi3, u32, <<, 1, 0)
SHIFT(__lshrsi3, u32, >>, 0, 0)
SHIFT(__ashrsi3, s32, >>, 0, 1)
SHIFT(__ashldi3, u64, <<, 1, 0)
SHIFT(__lshrdi3, u64, >>, 0, 0)
SHIFT(__ashrdi3, s64, >>, 0, 1)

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
    a += a;
  }
  return n;
}

s16 __clzdi2(u64 a) {
  u32 hi = (u32)(a >> 32);
  return hi ? __clzsi2(hi) : 32 + __clzsi2((u32)a);
}
