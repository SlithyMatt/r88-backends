/* The string functions (runtime/string.s), against plain loops: every
   length from 0 to 20 at each offset, memmove overlapping either way,
   bytes of $80 and above (compared unsigned), strncmp's limit, strchr of
   0 and of what isn't there, memset of an int past a byte. main returns
   0, or the number of the check that failed. */

typedef unsigned int size_t;
void *memcpy(void *, const void *, size_t);
void *memmove(void *, const void *, size_t);
void *memset(void *, int, size_t);
size_t strlen(const char *);
int memcmp(const void *, const void *, size_t);
int strcmp(const char *, const char *);
int strncmp(const char *, const char *, size_t);
char *strcpy(char *, const char *);
char *strchr(const char *, int);

#define SIZE 48
static unsigned char buf[SIZE], want[SIZE], src[SIZE];

/* Through volatile, so that the compilers don't make these calls */
static void fill(volatile unsigned char *p, unsigned seed)
{
	int i;
	for (i = 0; i < SIZE; i++)
		p[i] = (unsigned char)(seed + i * 37 + (i >> 2) * 101);
}

static int same(void)
{
	volatile unsigned char *p = buf, *q = want;
	int i;
	for (i = 0; i < SIZE; i++)
		if (p[i] != q[i])
			return 0;
	return 1;
}

static int sign(int x) { return x < 0 ? -1 : x > 0; }

int main(void)
{
	volatile unsigned char *w = want, *s = src;
	unsigned off, n, i, k;
	int check = 0;

	/* memcpy, memset */
	for (off = 0; off < 4; off++)
		for (n = 0; n <= 20; n++) {
			fill(src, n);
			fill(buf, 99);
			fill(want, 99);
			for (i = 0; i < n; i++)
				w[off + 3 + i] = s[off + i];
			check = 1;
			if (memcpy(buf + off + 3, src + off, n) != buf + off + 3 || !same())
				return check;
			for (i = 0; i < n; i++)
				w[off + i] = 0xA5;
			check = 2;
			if (memset(buf + off, 0x7A5, n) != buf + off || !same())
				return check;
		}

	/* memmove, both ways, overlapping or not */
	for (k = 0; k < 2; k++)
		for (off = 0; off < 6; off++)
			for (n = 0; n <= 20; n++) {
				unsigned from = k ? 10 : 10 + off, to = k ? 10 + off : 10;
				fill(buf, n + off);
				fill(want, n + off);
				fill(src, n + off);
				for (i = 0; i < n; i++)
					w[to + i] = s[from + i];
				check = 3;
				if (memmove(buf + to, buf + from, n) != buf + to || !same())
					return check;
			}

	/* strlen, strcpy, strcmp, strncmp, memcmp, strchr */
	{
		static char a[24], b[24];
		volatile char *va = a, *vb = b;
		for (n = 0; n <= 20; n++) {
			for (i = 0; i < n; i++)
				va[i] = vb[i] = (char)(0x21 + i * 13 % 0x50);
			va[n] = vb[n] = 0;
			check = 4;
			if (strlen(a) != n)
				return check;
			check = 5;
			if (strcmp(a, b) || strncmp(a, b, n + 3) || memcmp(a, b, n + 1))
				return check;
			check = 6;
			if (n && (strchr(a, a[n - 1]) != a + n - 1 || strchr(a, a[0]) != a))
				return check;
			check = 7;
			if (strchr(a, 0) != a + n || strchr(a, '~') != 0)
				return check;
			for (i = 0; i < n; i++) {
				char keep = vb[i];
				vb[i] = (char)(keep | 0x80);	/* bigger, as unsigned */
				check = 8;
				if (sign(strcmp(a, b)) != -1 || sign(strcmp(b, a)) != 1 ||
				    sign(memcmp(a, b, n)) != -1 || sign(memcmp(b, a, n)) != 1)
					return check;
				check = 9;
				if (sign(strncmp(a, b, n)) != -1 || strncmp(a, b, i))
					return check;
				vb[i] = keep;
			}
			if (n) {
				/* a prefix of the other */
				va[n - 1] = 0;
				check = 10;
				if (sign(strcmp(a, b)) != -1 || sign(strcmp(b, a)) != 1 ||
				    strncmp(a, b, n - 1) || sign(strncmp(b, a, n)) != 1)
					return check;
			}
			check = 11;
			for (i = 0; i < 24; i++)
				vb[i] = 'x';
			va[n] = 0;
			for (i = 0; i < n; i++)
				va[i] = (char)(0x80 + i);
			if (strcpy(b, a) != b || vb[n] != 0 || vb[n + 1] != 'x' || strcmp(a, b))
				return check;
		}
		check = 12;
		if (memcmp(a, b, 0) || strncmp("ab", "xy", 0))
			return check;
	}
	return 0;
}
