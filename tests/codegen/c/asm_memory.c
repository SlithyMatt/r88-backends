/* Inline asm outputs to memory: "+g" and "=g" on variables that live in
   memory (which Clang passes as indirect outputs, put in a register and then
   stored back), and "=m"/"+m" on scalars and structs. main returns 0, or the
   number of the first check that failed. */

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

  return failed;
}
