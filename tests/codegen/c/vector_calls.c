/* Passing and returning GCC's generic vectors (ABI.md 3.1 and 3.3): one of
   integers that is 1, 2, 4, 8 or 16 bytes is an integer of its size, and any
   other vector is a struct of its size. main returns 0, or the number of the
   first check that failed. */

#include <stdarg.h>

typedef unsigned char v1c __attribute__((vector_size(1)));
typedef unsigned char v2c __attribute__((vector_size(2)));
typedef unsigned char v8c __attribute__((vector_size(8)));
typedef short v2s __attribute__((vector_size(4)));
typedef short v4s __attribute__((vector_size(8)));
typedef unsigned short v4u __attribute__((vector_size(8)));
typedef short v8s __attribute__((vector_size(16)));
typedef long v2l __attribute__((vector_size(8)));
typedef long long v2ll __attribute__((vector_size(16)));
typedef unsigned char v32c __attribute__((vector_size(32)));
typedef float v1f __attribute__((vector_size(4)));
typedef float v2f __attribute__((vector_size(8)));
typedef float v4f __attribute__((vector_size(16)));
typedef double v2d __attribute__((vector_size(16)));

static int failed;
#define CHECK(n, cond)                                                         \
  do {                                                                         \
    if (!(cond) && !failed)                                                    \
      failed = (n);                                                            \
  } while (0)
#define NOINLINE __attribute__((noinline))

/* Calls: integer vectors of 1 to 16 bytes are integers of their size;
   other vectors are passed as structs are */
NOINLINE v1c f1(v1c a, int x) { a[0] += x; return a; }
NOINLINE v2c f2(int x, v2c a) { a[0] += x; a[1] -= x; return a; }
NOINLINE v2s f4(char c, v2s a, int x) { a[0] += c; a[1] += x; return a; }
NOINLINE v4s f8(int x, v4s a, char c) {
  v4s r = {a[3] + x, a[2], a[1], a[0] + c};
  return r;
}
NOINLINE long f16(int x, v8s a, int y) {
  long s = x * 1000L + y;
  for (int i = 0; i < 8; i++)
    s += a[i] * (i + 1);
  return s;
}
/* Doesn't fit in the places left: it and e go on the stack */
NOINLINE long f16s(int a, int b, int c, int d, v8s v, int e) {
  long s = a + b + c + d + e;
  for (int i = 0; i < 8; i++)
    s += v[i] * (i + 3);
  return s;
}
NOINLINE v4s fstk(long long a, long long b, v4s v, int x) {
  return v + (short)(a - b + x);
}
NOINLINE long f32(int x, v32c a, int y) {
  long s = x - y;
  for (int i = 0; i < 32; i++)
    s += a[i] * (i + 1);
  a[0] = 99; /* the callee's copy */
  return s;
}
NOINLINE v1f ff4(v1f a, int x) { a[0] *= x; return a; }
NOINLINE v2f ff8(int x, v2f a) {
  v2f r = {a[1] * x, a[0] + x};
  return r;
}
NOINLINE double fd16(v2d a, int x) { return a[0] * x + a[1]; }
NOINLINE v2l fl(v2l a, v2l b) { return a * 3 - b; }
NOINLINE long fva(int n, ...) {
  va_list ap;
  va_start(ap, n);
  v4s a = va_arg(ap, v4s);
  v2f b = va_arg(ap, v2f);
  int z = va_arg(ap, int);
  va_end(ap);
  return n + a[0] + a[3] * 10 + (long)(b[1] * 100) + z;
}

int main(void) {
  v1c r1 = f1((v1c){7}, 5);
  CHECK(1, r1[0] == 12);
  v2c r2 = f2(3, (v2c){10, 20});
  CHECK(2, r2[0] == 13 && r2[1] == 17);
  v2s r4 = f4(5, (v2s){100, -200}, 7);
  CHECK(3, r4[0] == 105 && r4[1] == -193);
  v4s r8 = f8(10, (v4s){1, 2, 3, 4}, 20);
  CHECK(4, r8[0] == 14 && r8[1] == 3 && r8[2] == 2 && r8[3] == 21);
  v8s a16 = {1, 2, 3, 4, 5, 6, 7, 8};
  CHECK(5, f16(2, a16, 9) == 2009 + 204);
  CHECK(6, f16s(1, 2, 3, 4, a16, 5) == 15 + 276);
  v4s rs = fstk(50, 20, (v4s){1, 2, 3, 4}, 1);
  CHECK(7, rs[0] == 32 && rs[3] == 35);
  v32c a32;
  for (int k = 0; k < 32; k++)
    a32[k] = k;
  CHECK(8, f32(100, a32, 1) == 99 + 10912 && a32[0] == 0);
  v1f rf = ff4((v1f){1.5f}, 4);
  CHECK(9, rf[0] == 6.0f);
  v2f r2f = ff8(2, (v2f){1.25f, 2.5f});
  CHECK(10, r2f[0] == 5.0f && r2f[1] == 3.25f);
  CHECK(11, fd16((v2d){1.5, 0.25}, 4) == 6.25);
  v2l lr = fl((v2l){100000L, -5L}, (v2l){1L, 2L});
  CHECK(12, lr[0] == 299999L && lr[1] == -17L);
  CHECK(13, fva(1000, (v4s){1, 2, 3, 4}, (v2f){0.5f, 0.75f}, 7) ==
                1000 + 1 + 40 + 75 + 7);

  return failed;
}
