/* Integer arithmetic, comparisons, shifts, conversions, memory, calls and
   control flow. main returns 0, or the number of the first check that
   failed. volatile keeps the optimizer from computing the answers. */

typedef unsigned char u8;
typedef signed char s8;

static int failed;
#define CHECK(n, cond)                                                         \
  do {                                                                         \
    if (!(cond) && !failed)                                                    \
      failed = (n);                                                            \
  } while (0)

volatile int vi[4] = {1234, -567, 7, 0};
volatile unsigned vu[2] = {50000u, 3u};
volatile u8 vb[3] = {200, 100, 0x81};
volatile long vl[2] = {100000L, -3L};
volatile long long vll[2] = {123456789012LL, -1000LL};

int global_counter;
char buf[16];

int add3(int a, int b, int c) { return a + b + c; }
u8 bytes(u8 a, u8 b) { return (u8)(a - b); }
int mixed(int x, char c) { return x - c; }
long lsum(long a, int b) { return a + b; }
int many(int a, int b, int c, int d, int e, int f, int g, int h, int i, int j,
         int k, int l) {
  return a - b + c - d + e - f + g - h + i - j + k - l;
}
int recurse(int n) { return n <= 1 ? 1 : n + recurse(n - 1); }

struct pair {
  int x, y;
};
struct small {
  u8 a, b;
};
struct big {
  int a[5];
};
struct pair mkpair(int x, int y) {
  struct pair p = {x, y};
  return p;
}
struct small swap(struct small s) {
  struct small t = {s.b, s.a};
  return t;
}
int sumbig(struct big b) { return b.a[0] + b.a[1] + b.a[2] + b.a[3] + b.a[4]; }
struct big mkbig(int k) {
  struct big b;
  for (int i = 0; i < 5; i++)
    b.a[i] = k * i;
  return b;
}

int apply(int (*f)(int), int x) { return f(x); }
int twice(int x) { return 2 * x; }
int negate(int x) { return -x; }

int sw(int k) {
  switch (k) {
  case 0: return 10;
  case 1: return 20;
  case 2: return 30;
  case 5: return 60;
  case 100: return 7;
  default: return -1;
  }
}

int main(void) {
  int a = vi[0], b = vi[1], c = vi[2], z = vi[3];
  unsigned ua = vu[0], ub = vu[1];
  u8 x = vb[0], y = vb[1], h = vb[2];

  CHECK(1, a + b == 667);
  CHECK(2, a - b == 1801);
  CHECK(3, a * c == 8638);
  CHECK(4, a / c == 176 && a % c == 2);
  CHECK(5, b / c == -81 && b % c == 0);
  CHECK(6, ua / ub == 16666 && ua % ub == 2);
  CHECK(7, (a & 0xff) == 0xd2 && (a | 1) == 1235 && (a ^ b) == -1765);
  CHECK(8, (a << 3) == 9872 && (b >> 2) == -142 && (ua >> 4) == 3125);
  CHECK(9, (a << c) == (int)(1234u * 128u) && (b >> c) == -5);
  CHECK(10, (u8)(x + y) == 44 && x > y && (s8)h < 0 && h > 0x80);
  CHECK(11, (int)(s8)h == -127 && (int)h == 129);
  CHECK(12, a > b && b < z && !(a < b) && ua > (unsigned)a && b <= -567);
  CHECK(13, (unsigned)b > ua && z == 0 && a != b);

  long l0 = vl[0], l1 = vl[1];
  CHECK(14, l0 + l1 == 99997L && l0 * l1 == -300000L);
  CHECK(15, l0 / l1 == -33333L && l0 % l1 == 1L);
  CHECK(16, (l0 << 4) == 1600000L && (l0 >> 3) == 12500L && l1 < l0);
  long long q0 = vll[0], q1 = vll[1];
  CHECK(17, q0 + q1 == 123456788012LL && q0 / q1 == -123456789LL);
  CHECK(18, q0 * 3 == 370370367036LL && (q0 >> 20) == 117737LL);

  CHECK(20, add3(a, b, c) == 674);
  CHECK(21, bytes(x, y) == 100 && mixed(a, 'A') == 1169);
  CHECK(22, lsum(l0, b) == 99433L);
  CHECK(23, many(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12) == -6);
  CHECK(24, recurse(c + 3) == 55);
  struct pair p = mkpair(a, b);
  CHECK(25, p.x == 1234 && p.y == -567);
  struct small s = {1, 2};
  s = swap(s);
  CHECK(26, s.a == 2 && s.b == 1);
  struct big bg = mkbig(c);
  CHECK(27, sumbig(bg) == 70);
  CHECK(28, apply(twice, a) == 2468 && apply(negate, b) == 567);

  int sum = 0;
  for (int i = 0; i < c * 3; i++)
    sum += i;
  CHECK(30, sum == 210);
  int arr[10];
  for (int i = 0; i < 10; i++)
    arr[i] = i * i;
  sum = 0;
  for (int i = 9; i >= 0; i--)
    sum += arr[i];
  CHECK(31, sum == 285);
  for (int i = 0; i < 15; i++)
    buf[i] = 'a' + i;
  buf[15] = 0;
  int n = 0;
  while (buf[n])
    n++;
  CHECK(32, n == 15 && buf[3] == 'd');
  CHECK(33, sw(c - 7) == 10 && sw(c - 5) == 30 && sw(5) == 60 &&
                sw(100) == 7 && sw(3) == -1);
  global_counter += a;
  global_counter -= c;
  CHECK(34, global_counter == 1227);
  return failed;
}
