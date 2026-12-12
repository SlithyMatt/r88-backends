/* Inline asm outputs to memory: "+g" and "=g" on variables that live in
   memory (which Clang passes as indirect outputs, put in a register and then
   stored back), and "=m"/"+m" on scalars and structs; and asm that reads
   and writes them through %N, which is an absolute address for one at a
   fixed address and (bc) for any other (ABI.md 3.5). main returns 0, or
   the number of the first check that failed. */

static int failed;
#define CHECK(n, cond)                                                         \
  do {                                                                         \
    if (!(cond) && !failed)                                                    \
      failed = (n);                                                            \
  } while (0)

struct S {
  int a, b;
  char c;
};

volatile int vi = -12345;
volatile long vl = 0x12345678L;
volatile long long vll = 0x123456789abcdef0LL;
int gi;
long gl;
struct S gs = {1, 2, 3};

__attribute__((noinline)) static void touch(void *p) { (void)p; }

unsigned char gc, gc2;
struct T {
  int i;
  unsigned char c[16];
} gt;

/* Through (bc) */
__attribute__((noinline)) static void set5a(unsigned char *p) {
  asm("lda #$5A\n\tsta %0" : "=m"(*p));
}
__attribute__((noinline)) static void copy_to_gc2(unsigned char *p) {
  asm("lda %1\n\tsta %0" : "=m"(gc2) : "m"(*p));
}
__attribute__((noinline)) static void bump(struct T *t) {
  asm("lda %0\n\tadd #$01\n\tsta %0" : "+m"(t->c[3]));
}

int main(void) {
  /* "+g" keeps the value */
  int i = vi;
  touch(&i);
  asm volatile("" : "+g"(i));
  CHECK(1, i == -12345);

  long l = vl;
  touch(&l);
  asm volatile("" : "+g"(l));
  CHECK(2, l == 0x12345678L);

  long long ll = vll;
  touch(&ll);
  asm volatile("" : "+g"(ll));
  CHECK(3, ll == 0x123456789abcdef0LL);

  /* "=g" with a tied input stores the input */
  gi = 0;
  asm volatile("" : "=g"(gi) : "0"(vi));
  CHECK(4, gi == -12345);

  gl = 0;
  asm volatile("" : "=g"(gl) : "0"(vl));
  CHECK(5, gl == 0x12345678L);

  int *p = &i;
  touch(&p);
  asm volatile("" : "+g"(p));
  CHECK(6, p == &i);

  /* "+m" and "=m" on scalars and structs */
  asm volatile("" : "+m"(gi));
  CHECK(7, gi == -12345);

  struct S s = gs;
  asm volatile("" : "+m"(s));
  CHECK(8, s.a == 1 && s.b == 2 && s.c == 3);

  asm volatile("" : "=m"(s) : "m"(gs));
  CHECK(9, s.a == 1 && s.b == 2 && s.c == 3);

  /* Both kinds at once, as in stkalign */
  int x;
  asm("" : "=g"(x), "+m"(s) : "0"(&x));
  CHECK(10, x == (int)&x);
  CHECK(11, s.a == 1 && s.b == 2 && s.c == 3);

  /* An absolute address */
  asm("lda #$A5\n\tsta %0" : "=m"(gc));
  CHECK(12, gc == 0xa5);
  asm("lda %1\n\tsta %0" : "=m"(gt.c[5]) : "m"(gc));
  CHECK(13, gt.c[5] == 0xa5);

  /* (bc) */
  unsigned char buf[4] = {0, 0, 0, 0};
  set5a(&buf[2]);
  CHECK(14, buf[2] == 0x5a && buf[1] == 0 && buf[3] == 0);
  copy_to_gc2(&buf[2]);
  CHECK(15, gc2 == 0x5a);
  gt.c[3] = 0x41;
  bump(&gt);
  CHECK(16, gt.c[3] == 0x42);

  /* A local, on the stack */
  unsigned char loc = 0;
  touch(&loc);
  asm volatile("lda #$33\n\tsta %0" : "=m"(loc));
  CHECK(17, loc == 0x33);

  return failed;
}
