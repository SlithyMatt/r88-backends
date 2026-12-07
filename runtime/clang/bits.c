/* For Clang only (GCC has libgcc's): counting leading zeros, which Clang
   calls rather than doing it inline, under libgcc's names. The result is
   an int. (Shifts are shift.s's.) */

typedef int s16;
typedef unsigned long u32;
typedef unsigned long long u64;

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
