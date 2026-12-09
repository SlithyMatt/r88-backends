#include <stdint.h>
#include "benchmark.h"

#define F32_ITERATIONS 128u
#define F64_ITERATIONS 32u

static volatile float f32_addend = 0.125f;
static volatile float f32_factor = 1.0009765625f;
static volatile double f64_addend = 0.125;
static volatile double f64_factor = 1.0009765625;

static float run_f32_add(void)
{
    float value = 1.25f;
    float addend = f32_addend;
    uint16_t i;
    for (i = 0; i < F32_ITERATIONS; i++)
        value += addend;
    return value;
}

static float run_f32_mul(void)
{
    float value = 1.125f;
    float factor = f32_factor;
    uint16_t i;
    for (i = 0; i < F32_ITERATIONS; i++)
        value *= factor;
    return value;
}

static float run_f32_div(void)
{
    float value = 1.25f;
    float factor = f32_factor;
    uint16_t i;
    for (i = 0; i < F32_ITERATIONS; i++)
        value /= factor;
    return value;
}

static double run_f64_add(void)
{
    double value = 1.25;
    double addend = f64_addend;
    uint16_t i;
    for (i = 0; i < F64_ITERATIONS; i++)
        value += addend;
    return value;
}

static double run_f64_mul(void)
{
    double value = 1.125;
    double factor = f64_factor;
    uint16_t i;
    for (i = 0; i < F64_ITERATIONS; i++)
        value *= factor;
    return value;
}

static double run_f64_div(void)
{
    double value = 1.25;
    double factor = f64_factor;
    uint16_t i;
    for (i = 0; i < F64_ITERATIONS; i++)
        value /= factor;
    return value;
}

static uint32_t bits32(float value)
{
    union {
        float f;
        uint32_t u;
    } bits;
    bits.f = value;
    return bits.u;
}

static uint32_t bits64(double value)
{
    union {
        double d;
        uint32_t u[2];
    } bits;
    bits.d = value;
    return bits.u[0] ^ bits.u[1];
}

int main(void)
{
    uint32_t start, end;
    float f32;
    double f64;

    start = benchmark_read_cycles();
    f32 = run_f32_add();
    end = benchmark_read_cycles();
    benchmark_report("float add", F32_ITERATIONS, start, end, bits32(f32));

    start = benchmark_read_cycles();
    f32 = run_f32_mul();
    end = benchmark_read_cycles();
    benchmark_report("float multiply", F32_ITERATIONS, start, end,
                     bits32(f32));

    start = benchmark_read_cycles();
    f32 = run_f32_div();
    end = benchmark_read_cycles();
    benchmark_report("float divide", F32_ITERATIONS, start, end,
                     bits32(f32));

    start = benchmark_read_cycles();
    f64 = run_f64_add();
    end = benchmark_read_cycles();
    benchmark_report("double add", F64_ITERATIONS, start, end, bits64(f64));

    start = benchmark_read_cycles();
    f64 = run_f64_mul();
    end = benchmark_read_cycles();
    benchmark_report("double multiply", F64_ITERATIONS, start, end,
                     bits64(f64));

    start = benchmark_read_cycles();
    f64 = run_f64_div();
    end = benchmark_read_cycles();
    benchmark_report("double divide", F64_ITERATIONS, start, end,
                     bits64(f64));

    return 0;
}
