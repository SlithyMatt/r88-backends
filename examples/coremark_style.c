/* A compact, original CoreMark-style integer workload for MiSTeRocket.
 * It combines matrix arithmetic, CRC, a state machine, and sorting; it is
 * not the official CoreMark source and does not produce a CoreMark score.
 */

#include <stdint.h>
#include <misterocket/io.h>
#include "benchmark.h"

#ifndef COREMARK_ITERATIONS
#define COREMARK_ITERATIONS 10
#endif

#if COREMARK_ITERATIONS < 1 || COREMARK_ITERATIONS > 65535
#error "COREMARK_ITERATIONS must be between 1 and 65535"
#endif

#define MATRIX_SIDE 6
#define MATRIX_SIZE (MATRIX_SIDE * MATRIX_SIDE)
#define SORT_SIZE   24
#define INPUT_SIZE  48

static int16_t matrix_a[MATRIX_SIZE];
static int16_t matrix_b[MATRIX_SIZE];
static int16_t matrix_c[MATRIX_SIZE];
static uint16_t sort_data[SORT_SIZE];
static uint8_t input_data[INPUT_SIZE];

static const uint8_t transitions[4][4] = {
	{0, 1, 2, 3},
	{2, 0, 3, 1},
	{1, 3, 0, 2},
	{3, 2, 1, 0}
};

static void initialize_data(void)
{
	uint8_t i;

	for (i = 0; i < MATRIX_SIZE; i++) {
		matrix_a[i] = (int16_t)(i % 13 + 1);
		matrix_b[i] = (int16_t)((i * 3) % 11 + 1);
		matrix_c[i] = 0;
	}
	for (i = 0; i < SORT_SIZE; i++)
		sort_data[i] = (uint16_t)((i * 73 + 19) % 1009);
	for (i = 0; i < INPUT_SIZE; i++)
		input_data[i] = (uint8_t)(i * 37 + 11);
}

static void matrix_kernel(void)
{
	uint8_t row, col, k;

	for (row = 0; row < MATRIX_SIDE; row++) {
		for (col = 0; col < MATRIX_SIDE; col++) {
			int16_t sum = 0;
			for (k = 0; k < MATRIX_SIDE; k++)
				sum += matrix_a[row * MATRIX_SIDE + k] *
				       matrix_b[k * MATRIX_SIDE + col];
			matrix_c[row * MATRIX_SIDE + col] = sum;
		}
	}
}

static uint16_t crc_kernel(void)
{
	uint16_t crc = 0xFFFF;
	uint8_t i, bit;

	for (i = 0; i < INPUT_SIZE; i++) {
		crc ^= (uint16_t)input_data[i] << 8;
		for (bit = 0; bit < 8; bit++) {
			if (crc & 0x8000)
				crc = (uint16_t)((crc << 1) ^ 0x1021);
			else
				crc <<= 1;
		}
		input_data[i] = (uint8_t)(input_data[i] + (uint8_t)crc + i);
	}
	return crc;
}

static uint16_t state_kernel(void)
{
	uint8_t state = 0;
	uint16_t checksum = 0;
	uint8_t i;

	for (i = 0; i < INPUT_SIZE; i++) {
		state = transitions[state][input_data[i] >> 6];
		checksum += (uint16_t)(state * 33 + input_data[i]);
	}
	return (uint16_t)(checksum ^ state);
}

static void sort_kernel(void)
{
	uint8_t i;

	for (i = 1; i < SORT_SIZE; i++) {
		uint16_t value = sort_data[i];
		uint8_t j = i;
		while (j && sort_data[j - 1] > value) {
			sort_data[j] = sort_data[j - 1];
			j--;
		}
		sort_data[j] = value;
	}
	for (i = 0; i < SORT_SIZE; i++)
		sort_data[i] = (uint16_t)((sort_data[i] +
			matrix_c[i % MATRIX_SIZE]) & 0x07FF);
}

int main(void)
{
	uint16_t iteration;
	uint32_t checksum = 0;
	uint32_t start, end;

	initialize_data();
	start = benchmark_read_cycles();
	for (iteration = 0; iteration < COREMARK_ITERATIONS; iteration++) {
		uint16_t crc, state;
		matrix_kernel();
		crc = crc_kernel();
		state = state_kernel();
		sort_kernel();
		checksum = (checksum * 33u) ^ crc ^ state ^
			sort_data[iteration % SORT_SIZE] ^
			(uint16_t)matrix_c[iteration % MATRIX_SIZE];
	}
	end = benchmark_read_cycles();

	benchmark_report("CoreMark-style integer benchmark",
			 (uint16_t)COREMARK_ITERATIONS, start, end, checksum);
	return 0;
}
