/* Inline asm operands in A ("a") and in BC, DD or EE ("x"), which both
   compilers move values into and out of around the asm. main returns 0, or
   the number of the first check that failed. */

static int failed;
#define CHECK(n, cond)                                                         \
  do {                                                                         \
    if (!(cond) && !failed)                                                    \
      failed = (n);                                                            \
  } while (0)

volatile unsigned char vb = 0xa5;
volatile int vi = -12345, vj = 0x1357;
unsigned char gc;
struct T {
  unsigned char c[40];
} gt;

/* An input in A, with a memory output through a pointer: BC gets the
   address (with an offset that needs A to add) while A is kept */
__attribute__((noinline, noipa)) static void store_a(struct T *t,
                                                     unsigned char v) {
  asm("sta %0" : "=m"(t->c[33]) : "a"(v));
}

/* "x" inputs and an output, beside a memory operand that takes BC */
__attribute__((noinline, noipa)) static int pick(int *p, int a, int b) {
  int r;
  asm("; %0 %1 %2 %3" : "=x"(r), "=m"(*p) : "0"(a), "x"(b));
  return r;
}

int main(void) {
  unsigned char v = vb;
  asm("sta %0" : "=m"(gc) : "a"(v));
  CHECK(1, gc == 0xa5);

  asm("sta %0" : "=m"(gc) : "a"((unsigned char)0x77));
  CHECK(2, gc == 0x77);

  unsigned char r;
  asm("lda #$42" : "=a"(r));
  CHECK(3, r == 0x42);

  r = vb;
  asm("add #$01" : "+a"(r));
  CHECK(4, r == 0xa6);

  store_a(&gt, vb);
  CHECK(5, gt.c[33] == 0xa5 && gt.c[32] == 0 && gt.c[34] == 0);

  int i;
  asm("" : "=x"(i) : "0"(vi));
  CHECK(6, i == -12345);

  int j = vj;
  asm("" : "+x"(j) : "x"(vi));
  CHECK(7, j == 0x1357);

  unsigned char c;
  asm("" : "=x"(c) : "0"(vb));
  CHECK(8, c == 0xa5);

  int m = 0;
  CHECK(9, pick(&m, vi, vj) == -12345);

  return failed;
}
