__attribute__((noinline))
static unsigned
sum12 (unsigned a, unsigned b, unsigned c, unsigned d,
       unsigned e, unsigned f, unsigned g, unsigned h,
       unsigned i, unsigned j, unsigned k, unsigned l)
{
	return a + b + c + d + e + f + g + h + i + j + k + l;
}

int
main (int argc, char **argv)
{
	unsigned base = (unsigned) argc;
	unsigned expected = 78 + 12 * base;

	(void) argv;
	return sum12 (base + 1, base + 2, base + 3, base + 4,
		      base + 5, base + 6, base + 7, base + 8,
		      base + 9, base + 10, base + 11, base + 12) != expected;
}
