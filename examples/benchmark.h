#ifndef R88_EXAMPLE_BENCHMARK_H
#define R88_EXAMPLE_BENCHMARK_H

#include <stdint.h>
#include <stdio.h>
#include <misterocket/sdk.h>

static uint32_t benchmark_read_cycles(void)
{
	uint32_t cycles = MR_IO8(0xFEF4);
	cycles |= (uint32_t)MR_IO8(0xFEF5) << 8;
	cycles |= (uint32_t)MR_IO8(0xFEF6) << 16;
	cycles |= (uint32_t)MR_IO8(0xFEF7) << 24;
	return cycles;
}

static void benchmark_report(const char *name, uint16_t iterations,
			     uint32_t start, uint32_t end, uint32_t checksum)
{
	uint32_t elapsed = end - start;

	printf("%s\n", name);
	printf("Iterations: %u\n", (unsigned int)iterations);
	printf("Checksum: %lu\n", (unsigned long)checksum);
	if (!start && !end) {
		printf("CPU cycles: unavailable (run mremu with --semihost)\n");
		return;
	}
	printf("CPU cycles: %lu\n", (unsigned long)elapsed);
	printf("Cycles/iteration: %lu\n",
	       (unsigned long)(elapsed / iterations));
}

#endif
