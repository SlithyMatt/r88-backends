/* Signed comparisons, which use the overflow flag (V): <, <=, > and >= of
   8, 16, 32 and 64 bits, against a reference that compares the values
   unsigned with their sign bits flipped (through volatile, so that the
   compiler can't turn it back into a signed comparison). Every byte
   against those near 0, the ends of the range and +-128, and every
   seventh; for the wider types, pairs of values around 0, the ends of the
   range and the byte boundaries, and pseudo-random pairs. Then the forms
   against 0 and -1 (the sign alone), branches as well as values, and
   min, max and abs. main returns 0, or the number of the check that
   failed. */

#include <stdint.h>

static volatile uint8_t vu8a, vu8b;
static volatile uint16_t vu16a, vu16b;
static volatile uint32_t vu32a, vu32b;
static volatile uint64_t vu64a, vu64b;

/* The reference: -1 for a < b, 0 for a == b, 1 for a > b */
static int ref8(int8_t a, int8_t b)
{
	vu8a = (uint8_t)a ^ 0x80;
	vu8b = (uint8_t)b ^ 0x80;
	return vu8a < vu8b ? -1 : vu8a != vu8b;
}

static int ref16(int16_t a, int16_t b)
{
	vu16a = (uint16_t)a ^ 0x8000;
	vu16b = (uint16_t)b ^ 0x8000;
	return vu16a < vu16b ? -1 : vu16a != vu16b;
}

static int ref32(int32_t a, int32_t b)
{
	vu32a = (uint32_t)a ^ 0x80000000ul;
	vu32b = (uint32_t)b ^ 0x80000000ul;
	return vu32a < vu32b ? -1 : vu32a != vu32b;
}

static int ref64(int64_t a, int64_t b)
{
	vu64a = (uint64_t)a ^ 0x8000000000000000ull;
	vu64b = (uint64_t)b ^ 0x8000000000000000ull;
	return vu64a < vu64b ? -1 : vu64a != vu64b;
}

/* The four comparisons as values and as branches, against the reference.
   noinline, so that each is compiled once, for unknown operands. */
#define CHECKS(T, name)                                                   \
	__attribute__((noinline)) static int name(T a, T b, int r)        \
	{                                                                 \
		int ok = (a < b) == (r < 0) && (a <= b) == (r <= 0) &&    \
			 (a > b) == (r > 0) && (a >= b) == (r >= 0);      \
		if (a < b) { if (r >= 0) ok = 0; } else if (r < 0) ok = 0;  \
		if (a > b) { if (r <= 0) ok = 0; } else if (r > 0) ok = 0;  \
		if (a <= b) { if (r > 0) ok = 0; } else if (r <= 0) ok = 0; \
		if (a >= b) { if (r < 0) ok = 0; } else if (r >= 0) ok = 0; \
		return ok;                                                \
	}
CHECKS(int8_t, cmp8)
CHECKS(int16_t, cmp16)
CHECKS(int32_t, cmp32)
CHECKS(int64_t, cmp64)

/* Against 0 and -1: the sign alone */
#define SIGNS(T, name)                                                    \
	__attribute__((noinline)) static int name(T a)                    \
	{                                                                 \
		int neg = ref64(a, 0) < 0;                                \
		int ok = (a < 0) == neg && (a >= 0) == !neg &&            \
			 (a <= -1) == neg && (a > -1) == !neg;            \
		if (a < 0) { if (!neg) ok = 0; } else if (neg) ok = 0;    \
		if (a >= 0) { if (neg) ok = 0; } else if (!neg) ok = 0;   \
		if (a > -1) { if (neg) ok = 0; } else if (!neg) ok = 0;   \
		if (a <= -1) { if (!neg) ok = 0; } else if (neg) ok = 0;  \
		return ok;                                                \
	}
SIGNS(int8_t, sign8)
SIGNS(int16_t, sign16)
SIGNS(int32_t, sign32)
SIGNS(int64_t, sign64)

/* Against other constants, which GCC compares as immediates */
__attribute__((noinline)) static int consts16(int16_t a)
{
	int r5 = ref16(a, 5), rm3 = ref16(a, -3), rmax = ref16(a, 32767);
	int rmin = ref16(a, -32768);
	return (a < 5) == (r5 < 0) && (a >= 5) == (r5 >= 0) && (a > 5) == (r5 > 0) &&
	       (a <= 5) == (r5 <= 0) && (a < -3) == (rm3 < 0) && (a > -3) == (rm3 > 0) &&
	       (a < 32767) == (rmax < 0) && (a > -32768) == (rmin > 0);
}

static uint32_t seed = 12345;

static uint32_t rnd(void)
{
	seed = seed * 1103515245ul + 12345;
	return seed;
}

static const int16_t edges16[] = {
	0, 1, -1, 2, -2, 0x7F, 0x80, -0x7F, -0x80, -0x81, 0xFF, 0x100, -0x100,
	0x7FFE, 0x7FFF, -0x7FFF, -0x8000, 0x4000, -0x4000, 0x1234, -0x1234,
};

static const int32_t edges32[] = {
	0, 1, -1, 0x7FFF, 0x8000, -0x8000, -0x8001, 0xFFFF, 0x10000, -0x10000,
	0x7FFFFFFFl, -0x7FFFFFFFl - 1, -0x7FFFFFFFl, 0x12345678l, -0x12345678l,
};

static const int64_t edges64[] = {
	0, 1, -1, 0x7FFFFFFFll, 0x80000000ll, -0x80000000ll, -0x80000001ll,
	0x100000000ll, -0x100000000ll, 0x7FFFFFFFFFFFFFFFll, -0x7FFFFFFFFFFFFFFFll - 1,
	-0x7FFFFFFFFFFFFFFFll, 0x123456789ABCDEFll, -0x123456789ABCDEFll,
};

#define N(a) (sizeof (a) / sizeof (a)[0])

int main(void)
{
	unsigned i, j;

	/* Every byte against those near the edges and every seventh */
	for (i = 0; i < 256; i++)
		for (j = 0; j < 256; j += (j < 3 || j > 252 || (j > 0x7C && j < 0x83)) ? 1 : 7) {
			int8_t a = (int8_t)i, b = (int8_t)j;
			if (!cmp8(a, b, ref8(a, b)))
				return 1;
		}
	for (i = 0; i < 256; i++)
		if (!sign8((int8_t)i))
			return 2;

	for (i = 0; i < N(edges16); i++)
		for (j = 0; j < N(edges16); j++)
			if (!cmp16(edges16[i], edges16[j], ref16(edges16[i], edges16[j])))
				return 3;
	for (i = 0; i < 2000; i++) {
		int16_t a = (int16_t)rnd(), b = (int16_t)rnd();
		if (i & 1)
			b = (int16_t)(a + (int8_t)rnd());	/* close together */
		if (!cmp16(a, b, ref16(a, b)) || !sign16(a) || !consts16(a))
			return 4;
	}
	for (i = 0; i < N(edges16); i++)
		if (!sign16(edges16[i]) || !consts16(edges16[i]))
			return 5;

	for (i = 0; i < N(edges32); i++)
		for (j = 0; j < N(edges32); j++)
			if (!cmp32(edges32[i], edges32[j], ref32(edges32[i], edges32[j])))
				return 6;
	for (i = 0; i < 500; i++) {
		int32_t a = (int32_t)rnd(), b = (int32_t)rnd();
		if (i & 1)
			b = a ^ (int32_t)(rnd() & 0xFFFF);	/* same high half */
		if (!cmp32(a, b, ref32(a, b)) || !sign32(a))
			return 7;
	}

	for (i = 0; i < N(edges64); i++)
		for (j = 0; j < N(edges64); j++)
			if (!cmp64(edges64[i], edges64[j], ref64(edges64[i], edges64[j])))
				return 8;
	for (i = 0; i < 200; i++) {
		int64_t a = (int64_t)(((uint64_t)rnd() << 32) | rnd()), b;
		b = i & 1 ? a ^ (int64_t)rnd() : (int64_t)(((uint64_t)rnd() << 32) | rnd());
		if (!cmp64(a, b, ref64(a, b)) || !sign64(a))
			return 9;
	}

	/* min, max and abs */
	for (i = 0; i < N(edges16); i++)
		for (j = 0; j < N(edges16); j++) {
			int16_t a = edges16[i], b = edges16[j];
			int r = ref16(a, b);
			int16_t mn = a < b ? a : b, mx = a > b ? a : b;
			if (mn != (r < 0 ? a : b) || mx != (r > 0 ? a : b))
				return 10;
			if (a != -0x8000 && (a < 0 ? -a : a) != (ref16(a, 0) < 0 ? (int16_t)(0 - a) : a))
				return 11;
		}
	return 0;
}
