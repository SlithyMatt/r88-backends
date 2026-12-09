#include <stdint.h>

static volatile uint8_t result;

__attribute__((noinline)) static uint8_t eq8(uint8_t value)
{
	if (value == 0)
		result = 1;
	else
		result = 2;
	return result;
}

__attribute__((noinline)) static uint8_t eq8_reversed(uint8_t value)
{
	if (0 == value)
		result = 3;
	else
		result = 4;
	return result;
}

__attribute__((noinline)) static uint8_t eq16(uint16_t value)
{
	if (value == 0)
		result = 5;
	else
		result = 6;
	return result;
}

__attribute__((noinline)) static uint8_t eq16_reversed(uint16_t value)
{
	if (0 == value)
		result = 7;
	else
		result = 8;
	return result;
}

__attribute__((noinline)) static uint8_t ne8(uint8_t value)
{
	if (value != 0)
		result = 9;
	else
		result = 10;
	return result;
}

__attribute__((noinline)) static uint8_t ne8_reversed(uint8_t value)
{
	if (0 != value)
		result = 11;
	else
		result = 12;
	return result;
}

__attribute__((noinline)) static uint8_t ne16(uint16_t value)
{
	if (value != 0)
		result = 13;
	else
		result = 14;
	return result;
}

__attribute__((noinline)) static uint8_t ne16_reversed(uint16_t value)
{
	if (0 != value)
		result = 15;
	else
		result = 16;
	return result;
}

int main(void)
{
	static const uint16_t values[] = {
		0, 1, 0x00ff, 0x0100, 0x7fff, 0x8000, 0xffff
	};
	unsigned i;

	if (eq8(0) != 1 || eq8(1) != 2 || eq8_reversed(0) != 3 ||
	    eq8_reversed(1) != 4 || ne8(0) != 10 || ne8(1) != 9 ||
	    ne8_reversed(0) != 12 || ne8_reversed(1) != 11)
		return 1;
	for (i = 0; i < sizeof values / sizeof values[0]; i++) {
		uint8_t expected = values[i] == 0 ? 5 : 6;
		uint8_t expected_reversed = values[i] == 0 ? 7 : 8;
		uint8_t expected_ne = values[i] != 0 ? 13 : 14;
		uint8_t expected_ne_reversed = values[i] != 0 ? 15 : 16;

		if (eq16(values[i]) != expected ||
		    eq16_reversed(values[i]) != expected_reversed ||
		    ne16(values[i]) != expected_ne ||
		    ne16_reversed(values[i]) != expected_ne_reversed)
			return 2;
	}
	return 0;
}
