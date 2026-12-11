/* GCC's generic vectors (vector_size): operations on them, which become
   operations on their elements. vector_calls.c passes and returns them.
   main returns 0, or the number of the first check that failed. volatile
   keeps the optimizer from computing the answers. */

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

volatile v4s vs1 = {1, -2, 300, -32768};
volatile v4s vs2 = {7, 5, -3, 2};
volatile v8c vc = {1, 2, 3, 250, 128, 0, 77, 255};
volatile v2l vl = {100000L, -70000L};
volatile v2ll vll = {0x123456789LL, -2LL};
volatile v4f vf = {1.5f, -2.0f, 0.25f, 100.0f};
volatile v2d vd = {3.0, -0.5};
volatile int vi = 2;

int main(void) {
  v4s a = vs1, b = vs2;

  /* Arithmetic, element by element */
  v4s s = a + b, d = a - b, m = a * b;
  CHECK(1, s[0] == 8 && s[1] == 3 && s[2] == 297 && s[3] == -32766);
  CHECK(2, d[0] == -6 && d[1] == -7 && d[2] == 303 && d[3] == 32766);
  CHECK(3, m[0] == 7 && m[1] == -10 && m[2] == -900 && m[3] == 0);
  v4s q = a / b, r = a % b;
  CHECK(4, q[0] == 0 && q[1] == 0 && q[2] == -100 && q[3] == -16384);
  CHECK(5, r[0] == 1 && r[1] == -2 && r[2] == 0 && r[3] == 0);
  v4s l = (v4s){1, 2, 3, 4} << 2, n = a >> 1;
  CHECK(6, l[0] == 4 && l[3] == 16 && n[1] == -1 && n[3] == -16384);
  v4u u = (v4u)a >> 8;
  CHECK(7, u[0] == 0 && u[1] == 0xff && u[3] == 0x80);
  v4s x = (a & b) | ~(a ^ b);
  CHECK(8, x[0] == ((1 & 7) | ~(1 ^ 7)) && x[2] == ((300 & -3) | ~(300 ^ -3)));
  CHECK(9, (-a)[1] == 2);

  /* Comparisons give -1 or 0 in each element */
  v4s lt = a < b, eq = a == (v4s){1, 0, 300, 0};
  CHECK(10, lt[0] == -1 && lt[1] == -1 && lt[2] == 0 && lt[3] == -1);
  CHECK(11, eq[0] == -1 && eq[1] == 0 && eq[2] == -1 && eq[3] == 0);

  /* Bytes, with wraparound */
  v8c c = vc, c2 = c + c;
  CHECK(12, c2[3] == 244 && c2[4] == 0 && c2[7] == 254 && c2[6] == 154);

  /* 32- and 64-bit elements */
  v2l w = vl * 2 + 1;
  CHECK(13, w[0] == 200001L && w[1] == -139999L);
  v2ll ww = vll + vll;
  CHECK(14, ww[0] == 0x2468ACF12LL && ww[1] == -4LL);

  /* Floating point */
  v4f f = vf * 2.0f - 1.0f;
  CHECK(15, f[0] == 2.0f && f[1] == -5.0f && f[2] == -0.5f && f[3] == 199.0f);
  v2d g = vd / 2.0;
  CHECK(16, g[0] == 1.5 && g[1] == -0.25);

  /* Elements at an index that isn't a constant */
  int i = vi;
  v4s e = a;
  e[i] = 42;
  CHECK(17, e[i] == 42 && e[i + 1] == -32768 && a[i - 1] == -2);

  /* Conversions */
  v4f cf = __builtin_convertvector(a, v4f);
  CHECK(18, cf[2] == 300.0f && cf[3] == -32768.0f);
  v4s cs = __builtin_convertvector(vf, v4s);
  CHECK(19, cs[0] == 1 && cs[1] == -2 && cs[3] == 100);

  return failed;
}
