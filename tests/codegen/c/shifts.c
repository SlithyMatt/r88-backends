/* Shifts of 32 and 64 bits by constants, which go inline by whole bytes
   and to __ashlsi3 etc. otherwise, and unions of bytes, which SROA makes
   into vectors. main returns 0, or the number of the first check that
   failed. volatile keeps the optimizer from computing the answers. */

typedef unsigned char u8;
typedef unsigned long u32;
typedef long s32;
typedef unsigned long long u64;
typedef long long s64;

static int failed;
#define CHECK(n, cond)                                                         \
  do {                                                                         \
    if (!(cond) && !failed)                                                    \
      failed = (n);                                                            \
  } while (0)

volatile u32 vu = 0x89ABCDEFul;
volatile s32 vs = -0x12345678l;
volatile u64 vU = 0x0123456789ABCDEFull;
volatile s64 vS = -0x0123456789ABCDEFll;

/* The bytes of a word, little-endian, and back */
u32 swap_halves(u32 x) {
  union {
    u32 v;
    u8 b[4];
  } in, out;
  in.v = x;
  out.b[0] = in.b[2];
  out.b[1] = in.b[3];
  out.b[2] = in.b[0];
  out.b[3] = in.b[1];
  return out.v;
}

int main(void) {
  u32 u = vu;
  s32 s = vs;
  u64 U = vU;
  s64 S = vS;

  CHECK(1, u << 1 == 0x13579BDEul);
  CHECK(2, u << 8 == 0xABCDEF00ul);
  CHECK(3, u << 12 == 0xBCDEF000ul);
  CHECK(4, u << 24 == 0xEF000000ul);
  CHECK(5, u >> 3 == 0x113579BDul);
  CHECK(6, u >> 16 == 0x89ABul);
  CHECK(7, u >> 31 == 1);
  CHECK(8, s >> 4 == -0x1234568l);
  CHECK(9, s >> 8 == -0x123457l);
  CHECK(10, s >> 24 == -0x13l);
  CHECK(11, s >> 31 == -1);

  CHECK(20, U << 3 == 0x091A2B3C4D5E6F78ull);
  CHECK(21, U << 8 == 0x23456789ABCDEF00ull);
  CHECK(22, U << 32 == 0x89ABCDEF00000000ull);
  CHECK(23, U << 35 == 0x4D5E6F7800000000ull);
  CHECK(24, U << 56 == 0xEF00000000000000ull);
  CHECK(25, U >> 1 == 0x0091A2B3C4D5E6F7ull);
  CHECK(26, U >> 16 == 0x00000123456789ABull);
  CHECK(27, U >> 40 == 0x0000000000012345ull);
  CHECK(28, U >> 63 == 0);
  CHECK(29, S >> 5 == -0x00091A2B3C4D5E70ll);
  CHECK(30, S >> 24 == -0x000000012345678All);
  CHECK(31, S >> 48 == -0x124ll);
  CHECK(32, S >> 63 == -1);

  CHECK(40, swap_halves(u) == 0xCDEF89ABul);
  return failed;
}
