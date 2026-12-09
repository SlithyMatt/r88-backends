#include <misterocket/far_iter.h>
#include "benchmark.h"

#define FAR_BYTES 4096u
#define ITERATIONS 8u

__far uint8_t data[FAR_BYTES];

static uint32_t sum_far(void)
{
    uint32_t sum = 0;
    uint16_t i;
    for (i = 0; i < FAR_BYTES; i++)
        sum += data[i];
    return sum;
}

static uint32_t sum_far_iter(void)
{
    r88_far_iter_t iter;
    uint32_t sum = 0;
    uint16_t i;
    r88_far_iter_begin(&iter, (uint32_t)data);
    for (i = 0; i < FAR_BYTES; i++)
        sum += r88_far_iter_read8(&iter);
    r88_far_iter_end(&iter);
    return sum;
}

int main(void)
{
    uint16_t i, iteration;
    uint32_t start, end, helper_checksum = 0, iter_checksum = 0;

    for (i = 0; i < FAR_BYTES; i++)
        data[i] = (uint8_t)(i * 17u + 3u);

    start = benchmark_read_cycles();
    for (iteration = 0; iteration < ITERATIONS; iteration++)
        helper_checksum += sum_far();
    end = benchmark_read_cycles();
    benchmark_report("Far access: per-element helper", ITERATIONS,
                     start, end, helper_checksum);

    start = benchmark_read_cycles();
    for (iteration = 0; iteration < ITERATIONS; iteration++)
        iter_checksum += sum_far_iter();
    end = benchmark_read_cycles();
    benchmark_report("Far access: mapped iterator", ITERATIONS,
                     start, end, iter_checksum);

    return helper_checksum != iter_checksum;
}
