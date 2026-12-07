/* The C library's standard streams (picolibc's tinystdio): stdin reads
   with __r88_getc, stdout and stderr write with __r88_putc. libr88rt has
   the default ones, for mremu's semihosting port; a board library
   (libmisterocket) gives its own __r88_putc. scripts/build-libc.sh adds
   this file to libc.a. */

#include <stdio.h>

void __r88_putc(char c);
int __r88_getc(void);

static int r88_put(char c, FILE *f)
{
	(void)f;
	__r88_putc(c);
	return (unsigned char)c;
}

static int r88_get(FILE *f)
{
	int c = __r88_getc();
	(void)f;
	return c < 0 ? _FDEV_EOF : c;
}

static FILE __r88_stdio = FDEV_SETUP_STREAM(r88_put, r88_get, NULL, _FDEV_SETUP_RW);

FILE *const stdin = &__r88_stdio;
FILE *const stdout = &__r88_stdio;
FILE *const stderr = &__r88_stdio;
