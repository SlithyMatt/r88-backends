/* Inline asm register operands wider than one register, and inputs tied to
   outputs of another width, which take the input's low part. main returns 0,
   or the number of the first check that failed. */

static int failed;
#define CHECK(n, cond)                                                         \
  do {                                                                         \
    if (!(cond) && !failed)                                                    \
      failed = (n);                                                            \
  } while (0)

volatile long vl = -2038094497L;
volatile long long vll = 0x123456789abcdef0LL;
volatile int vi = -12345;
volatile unsigned char vb = 0xa5;

int main(void) {
  long l;
  asm("" : "=r"(l) : "0"(vl));
  CHECK(1, l == -2038094497L);

  long long ll;
  asm("" : "=r"(ll) : "0"(vll));
  CHECK(2, ll == 0x123456789abcdef0LL);

  int i;
  asm("" : "=r"(i) : "0"(vll));
  CHECK(3, i == (int)0xdef0);

  long l2;
  asm("" : "=r"(l2) : "0"(vll));
  CHECK(4, l2 == (long)0x9abcdef0L);

  unsigned char b;
  asm("" : "=r"(b) : "0"(vi));
  CHECK(5, b == (unsigned char)-12345);

  int i2;
  asm("" : "=r"(i2) : "0"(vb));
  CHECK(6, (unsigned char)i2 == 0xa5);

  /* Untied inputs in several registers */
  long l3 = vl;
  long long ll3 = vll;
  asm volatile("" : : "r"(l3), "r"(ll3));
  CHECK(7, l3 == -2038094497L && ll3 == 0x123456789abcdef0LL);

  /* Outputs in several registers, from inputs that aren't tied */
  long l4 = vl;
  asm("" : "=r"(l4) : "r"(vi), "0"(l4));
  CHECK(8, l4 == -2038094497L);

  return failed;
}
