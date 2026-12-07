/* Counting leading zeros of 32 and 64 bits (__builtin_clzl and
   __builtin_clzll: Clang calls runtime/clang/clz.s, GCC libgcc's), for a
   1 at each place with any bits below it. main returns 0, or the number of
   the check that failed. */

int main(void)
{
	volatile unsigned long one = 1, low = 0x5A5A5A5Aul;
	volatile unsigned long long one64 = 1, low64 = 0x5A5A5A5A5A5A5A5Aull;
	int i;
	for (i = 0; i < 32; i++) {
		unsigned long x = one << i;
		if (__builtin_clzl(x) != 31 - i || __builtin_clzl(x | (low & (x - 1))) != 31 - i)
			return 1;
	}
	for (i = 0; i < 64; i++) {
		unsigned long long x = one64 << i;
		if (__builtin_clzll(x) != 63 - i || __builtin_clzll(x | (low64 & (x - 1))) != 63 - i)
			return 2;
	}
	return 0;
}
