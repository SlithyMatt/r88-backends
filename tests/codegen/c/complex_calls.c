/* Passing and returning complex values (ABI.md 3.1 and 3.3): each is an
   integer of its size, the real part in its low bytes. main returns 0, or
   the number of the first check that failed. */

#include <stdarg.h>

typedef _Complex char cc;
typedef _Complex int ci;
typedef _Complex long cl;
typedef _Complex long long cll;
typedef _Complex float cf;
typedef _Complex double cd;

/* A complex value from its parts (a brace list sets only the real part) */
#define MK(T, r, i)                                                            \
  ({                                                                           \
    T z_;                                                                      \
    __real__ z_ = (r);                                                         \
    __imag__ z_ = (i);                                                         \
    z_;                                                                        \
  })

static int failed;
#define CHECK(n, cond)                                                         \
  do {                                                                         \
    if (!(cond) && !failed)                                                    \
      failed = (n);                                                            \
  } while (0)
#define NOINLINE __attribute__((noinline))

/* 2 bytes: one place, the imaginary part in its high byte */
NOINLINE cc gc(int x, cc z, char y) {
  return MK(cc, __imag__ z + x, __real__ z + y);
}
/* 4 bytes, after a char in A */
NOINLINE ci gi(char c, ci z, int x) { return z * 2 + MK(ci, c, x); }
NOINLINE cl gl(cl z, int x) {
  return MK(cl, __imag__ z * x, __real__ z - x);
}
/* 16 bytes: eight places, and the result in memory */
NOINLINE cll gll(int x, cll z) { return z + x; }
/* 8 bytes: four places, and the result in BC, DD, EE and __r0 */
NOINLINE cf gf(int x, cf z) { return z * MK(cf, 0, 1) + x; }
NOINLINE cd gd(cd z, int x) { return z * x; }
/* Doesn't fit in the places left: it and x go on the stack */
NOINLINE double gstk(long long a, long long b, cf z, int x) {
  return __real__ z * (a - b) + __imag__ z + x;
}
NOINLINE long gva(int n, ...) {
  va_list ap;
  va_start(ap, n);
  ci a = va_arg(ap, ci);
  cd b = va_arg(ap, cd);
  cc c = va_arg(ap, cc);
  int z = va_arg(ap, int);
  va_end(ap);
  return n + __real__ a + __imag__ a * 10 + (long)(__imag__ b * 100) +
         __imag__ c * 1000L + z;
}

int main(void) {
  cc rc = gc(100, MK(cc, 5, -7), 3);
  CHECK(1, __real__ rc == 93 && __imag__ rc == 8);
  ci ri = gi(4, MK(ci, 10, -20), 9);
  CHECK(2, __real__ ri == 24 && __imag__ ri == -31);
  cl rl = gl(MK(cl, 100000L, -3L), 7);
  CHECK(3, __real__ rl == -21L && __imag__ rl == 99993L);
  cll rll = gll(5, MK(cll, 0x100000000LL, -2LL));
  CHECK(4, __real__ rll == 0x100000005LL && __imag__ rll == -2LL);
  cf rf = gf(1, MK(cf, 2.0f, 3.0f));
  CHECK(5, __real__ rf == -2.0f && __imag__ rf == 2.0f);
  cd rd = gd(MK(cd, 1.5, -0.25), 4);
  CHECK(6, __real__ rd == 6.0 && __imag__ rd == -1.0);
  CHECK(7, gstk(50, 20, MK(cf, 0.5f, 2.0f), 3) == 20.0);
  CHECK(8, gva(1000, MK(ci, 1, 2), MK(cd, 0.5, 0.75), MK(cc, 1, 2), 7) ==
               1000 + 1 + 20 + 75 + 2000 + 7);
  return failed;
}
