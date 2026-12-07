/* printf of floating point (-DPICOLIBC_FLOAT_PRINTF_SCANF picks it), and
   some of libm. (powf, the trigonometric functions and float scanf are
   each 10-20 KB: together, more than a program's main code bank holds.) */
#include <math.h>
#include <stdio.h>

static int near(float x, float want)
{
	return fabsf(x - want) <= 1e-5f * fabsf(want) + 1e-6f;
}

int main(void)
{
	volatile float x = 2.0f;

	printf("%.3f %.2e %g\n", printf_float(3.14159f), printf_float(12345.678f),
	       printf_float(0.5f));
	if (!near(sqrtf(x), 1.41421356f) || floorf(-x / 3) != -1.0f ||
	    ceilf(x / 3) != 1.0f || !near(fmodf(7.5f, x), 1.5f) ||
	    !near(ldexpf(x, 4), 32.0f))
		return 2;
	printf("ok\n");
	return 0;
}
