/* Values in registers across a call, for test_debug_info.py and
   scripts/test-package.sh to find where they are */
#define NI __attribute__((noinline))

volatile int sink;
int x = 7;

NI int inner(char c, int i, long l, int *p)
{
	sink = c + i + (int) l + *p;
	return sink;
}

NI int mid(char c, int i, long l, int *p)
{
	int r = inner(c + 1, i + 1, l + 1, p);
	return r + c + i + (int) l + *p;
}

int main(void)
{
	return mid(5, 1000, 100000L, &x) == 0;
}
