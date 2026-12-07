/* stdio: formatted output to strings and stdout, and input from stdin */
#include <stdio.h>
#include <string.h>

int main(void)
{
	char buf[40];
	int n, x = 0;
	char word[8];

	n = snprintf(buf, sizeof buf, "[%5d|%-4s|%04x|%c|%ld|%u]", -42, "ab", 0x1F, 'Z', 123456789L, 65535u);
	puts(buf);
	printf("%d\n", n);
	n = snprintf(buf, 6, "%s", "truncated");
	printf("%s %d\n", buf, n);
	fputs("to stderr\n", stderr);
	putchar('!');
	putchar('\n');
	if (scanf("%d %7s", &x, word) != 2)
		return 1;
	printf("read %d and %s\n", x * 2, word);
	while ((n = getchar()) != EOF && n != '\n')
		;
	printf("then %d\n", getchar() == EOF);
	return 0;
}
