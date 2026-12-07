/* The routines compilers call for what the Rocket88 has no instruction
   for, under their libgcc names: multiplication, division and remainder
   of 16, 32 and 64-bit integers.

   These use only shifts, additions and comparisons: a "*", "/" or "%"
   here would be a call to itself. */

typedef unsigned int u16;
typedef int s16;
typedef unsigned long u32;
typedef long s32;
typedef unsigned long long u64;
typedef long long s64;

#define MUL(name, T)                                                           \
  T name(T a, T b) {                                                           \
    T r = 0;                                                                   \
    while (b) {                                                                \
      if (b & 1)                                                               \
        r += a;                                                                \
      a <<= 1;                                                                 \
      b >>= 1;                                                                 \
    }                                                                          \
    return r;                                                                  \
  }

/* Unsigned n / d, and the remainder in *rem: shift-and-subtract, one bit
   of the quotient a step, shifting by one bit only (a shift by a variable
   amount is a loop, and a slow one for 64 bits). Division by 0 gives all
   ones, remainder n. */
#define UDIVMOD(name, T, BITS)                                                 \
  static T name(T n, T d, T *rem) {                                            \
    T r = 0;                                                                   \
    for (int i = 0; i < BITS; ++i) {                                           \
      r = (r << 1) | (n >> (BITS - 1));                                        \
      n <<= 1;                                                                 \
      if (r >= d) {                                                            \
        r -= d;                                                                \
        n |= 1;                                                                \
      }                                                                        \
    }                                                                          \
    *rem = r;                                                                  \
    return n;                                                                  \
  }

#define DIVS(bits, U, S, udivmod)                                              \
  U __udiv##bits(U a, U b) {                                                   \
    U r;                                                                       \
    return udivmod(a, b, &r);                                                  \
  }                                                                            \
  U __umod##bits(U a, U b) {                                                   \
    U r;                                                                       \
    udivmod(a, b, &r);                                                         \
    return r;                                                                  \
  }                                                                            \
  /* Signed: the quotient rounds toward 0, the remainder has a's sign */      \
  S __div##bits(S a, S b) {                                                    \
    U r;                                                                       \
    U ua = a < 0 ? -(U)a : (U)a, ub = b < 0 ? -(U)b : (U)b;                    \
    U q = udivmod(ua, ub, &r);                                                 \
    return (a < 0) != (b < 0) ? -(S)q : (S)q;                                  \
  }                                                                            \
  S __mod##bits(S a, S b) {                                                    \
    U r;                                                                       \
    U ua = a < 0 ? -(U)a : (U)a, ub = b < 0 ? -(U)b : (U)b;                    \
    udivmod(ua, ub, &r);                                                       \
    return a < 0 ? -(S)r : (S)r;                                               \
  }

MUL(__mulhi3, u16)
MUL(__mulsi3, u32)
MUL(__muldi3, u64)

UDIVMOD(udivmod16, u16, 16)
UDIVMOD(udivmod32, u32, 32)
UDIVMOD(udivmod64, u64, 64)

DIVS(hi3, u16, s16, udivmod16)
DIVS(si3, u32, s32, udivmod32)
DIVS(di3, u64, s64, udivmod64)
