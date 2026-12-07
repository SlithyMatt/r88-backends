/* The rest of the library: memory, strings, conversions, sorting,
   setjmp/longjmp, constructors and exit's destructors. Prints "ok", or
   returns the number of the check that failed. */
#include <ctype.h>
#include <setjmp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int failed;
#define CHECK(n, cond) do { if (!(cond) && !failed) failed = (n); } while (0)

static int constructed;
__attribute__((constructor)) static void construct(void) { constructed = 1234; }
static void at_exit(void) { puts("at exit"); }
__attribute__((destructor)) static void destruct(void) { puts("destructor"); }

static int cmp(const void *a, const void *b)
{
	return *(const int *)a - *(const int *)b;
}

static jmp_buf env;
static volatile int depth;

static void dive(int n)
{
	depth = n;
	if (n == 5)
		longjmp(env, 42);
	dive(n + 1);
}

int initialized = 0x5AA5;
char text[] = "data";

int main(void)
{
	char buf[32];
	int a[8] = {5, -3, 9, 0, 2, 7, -8, 1};
	char *p, *q;
	int r;

	CHECK(1, constructed == 1234);
	CHECK(2, initialized == 0x5AA5 && strcmp(text, "data") == 0);
	p = malloc(100);
	q = malloc(200);
	CHECK(3, p && q && p != q);
	memset(p, 'x', 100);
	p = realloc(p, 300);
	CHECK(4, p && p[0] == 'x' && p[99] == 'x');
	free(p);
	free(q);
	p = calloc(10, 3);
	CHECK(5, p && p[0] == 0 && p[29] == 0);
	free(p);

	strcpy(buf, "Rocket");
	strcat(buf, "88");
	CHECK(6, strlen(buf) == 8 && strcmp(buf, "Rocket88") == 0);
	CHECK(7, strchr(buf, '8') == buf + 6 && strrchr(buf, '8') == buf + 7);
	CHECK(8, strncmp(buf, "Rocket99", 6) == 0 && memcmp(buf, "Rocket89", 8) < 0);
	CHECK(9, strstr(buf, "ket") == buf + 3 && toupper('q') == 'Q' && isdigit('7'));

	CHECK(10, atoi("-1234") == -1234 && strtol("7fffffff", NULL, 16) == 0x7FFFFFFFL);
	CHECK(11, strtoul("4000000000", &p, 10) == 4000000000UL && *p == 0);
	CHECK(12, abs(-5) == 5 && labs(-70000L) == 70000L);
	{
		div_t d = div(17, 5);
		CHECK(13, d.quot == 3 && d.rem == 2);
	}

	qsort(a, 8, sizeof a[0], cmp);
	for (r = 1; r < 8; r++)
		CHECK(14, a[r - 1] <= a[r]);
	{
		int key = 7;
		int *found = bsearch(&key, a, 8, sizeof a[0], cmp);
		CHECK(15, found && *found == 7);
	}

	r = setjmp(env);
	if (r == 0) {
		dive(0);
		CHECK(16, 0);
	}
	CHECK(17, r == 42 && depth == 5);

	if (failed)
		return failed;
	atexit(at_exit);
	puts("ok");
	exit(0);
}
