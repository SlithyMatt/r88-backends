/* Frames of every shape, for test_unwind.py to step through */
#include <stdarg.h>

#ifdef STATIC_FRAMES
#define NO_ALLOCA	/* CFAs from __r15 */
#endif

#define NI __attribute__((noinline))

volatile int sink;
volatile int zero;

NI int leaf(int a)
{
	return a + sink;
}

/* A frame moved with PHP */
NI int small(int *p, int a)
{
	int v[2];
	v[0] = a;
	v[1] = leaf(a);
	*p = v[0] + v[1];
	return leaf(v[1]);
}

/* A frame too big for that, with arguments in A, BC, DD, EE and __rN */
NI int big(char a, int b, int c, int d, int e, int f, long g)
{
	int v[60];
	for (int i = 0; i < 60; i += 20)
		v[i] = a + b;
	small(&v[c & 1], d);
	return v[20] + c + d * e + f + (int) g + leaf(v[c & 1]);
}

/* Every argument place taken, and more on the stack */
NI int full(char a, int b, int c, int d, int e, int f, int g, int h, int i,
	    int j, int k, int l, int m, int n)
{
	volatile int v[40];
	v[0] = a + b + c + d + e + f + g + h;
	v[39] = leaf(i + j + k + l + m + n);
	return v[0] + v[39];
}

/* Returns in the middle */
NI int early(int a, int b)
{
	int v[10];
	if (a == 0)
		return leaf(b);
	v[a] = b;
	if (small(&v[1], a) == sink + 99)
		return 7;
	sink = v[1];
	if (b == 3) {
		leaf(v[a]);
		return leaf(b) + v[1];
	}
	leaf(b + 1);
	return v[1] + v[a];
}

/* Values kept in __r8-__r15 across calls */
NI int kept(int a, int b, int c, int d)
{
	int w = leaf(a), x = leaf(b), y = leaf(c), z = leaf(d);
	for (int i = 0; i < 2; i++) {
		w += leaf(x + i);
		x += leaf(y);
		y += leaf(z);
		z += leaf(a);
	}
	return w + x + y + z + a + b + c + d;
}

NI int recurse(int n, int acc)
{
#ifdef STATIC_FRAMES
	return kept(n, acc, 2, 3);
#else
	int v[3];
	v[0] = n;
	v[1] = acc;
	if (n == 0)
		return kept(acc, 1, 2, 3);
	v[2] = recurse(n - 1, acc + v[0]);
	return v[0] + v[1] + v[2] + leaf(n);
#endif
}

NI long sum(int n, ...)
{
	long total = 0;
	va_list ap;
	va_start(ap, n);
	while (n--)
		total += va_arg(ap, int);
	va_end(ap);
	return total * leaf(2);
}

struct s { int v[12]; };

NI struct s make(int a)
{
	struct s r;
	for (int i = 0; i < 12; i++)
		r.v[i] = a;
	r.v[3] = leaf(a);
	return r;
}

#ifdef STATIC_FRAMES	/* which can't be in recursion or called through pointers */
#define EARLY 0
#define KEPT 0
#else
#define EARLY early
#define KEPT kept
#endif
typedef int (*fn)(int, int);
typedef int (*fn8)(int, int, int, int);

NI int through(fn f, fn8 g, int a)
{
#ifdef STATIC_FRAMES
	return a;
#endif
	int r = f(a, 3);
	return r + g(a, r, r + 1, a) + f(0, a);
}

NI double real(double a, int b)
{
	return b ? a : a + b;
}

#ifndef NO_ALLOCA
NI int dynamic(int n)
{
	int *v = __builtin_alloca(n * sizeof (int));
	for (int i = 0; i < n; i++)
		v[i] = i;
	small(v, n);
	int r = kept(v[0], v[1], n, 4);
	for (int i = 0; i < 2; i++) {
		int w[n + i];
		w[0] = r;
		r += small(w, i) + w[0];
	}
	return through(EARLY, KEPT, r) + v[0];
}
#endif

int main(void)
{
	int t = 0, u;
	sink = 1;
	t += small(&u, 4);
	t += big(1, 2, 3, 4, 5, 6, 7) + u;
	t += full(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14);
	t += early(zero, 1) + early(zero + 1, 3) + early(zero + 1, 4);
	t += kept(1, 2, 3, 4);
	t += recurse(2, t);
	t += (int) sum(4, 1, 2, 3, 4);
	struct s s = make(t);
	t += s.v[3];
	t += through(EARLY, KEPT, 1);
	t += real(1.0, t) > 2.0;
#ifndef NO_ALLOCA
	t += dynamic(5);
#endif
	sink = t;
	return 0;
}
