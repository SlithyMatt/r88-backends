/* An original Dhrystone-style workload for MiSTeRocket. It exercises
 * records, pointers, enums, arrays, strings and integer procedures; it is
 * not the official Dhrystone 2.1 source or a calibrated DMIPS result.
 */

#include <stdint.h>
#include <string.h>
#include "benchmark.h"

#ifndef DHRYSTONE_ITERATIONS
#define DHRYSTONE_ITERATIONS 1000
#endif

#if DHRYSTONE_ITERATIONS < 1 || DHRYSTONE_ITERATIONS > 65535
#error "DHRYSTONE_ITERATIONS must be between 1 and 65535"
#endif

typedef enum {
	IDENT_1,
	IDENT_2,
	IDENT_3,
	IDENT_4,
	IDENT_5
} enumeration_t;

typedef struct record {
	struct record *next;
	enumeration_t kind;
	int16_t number;
	char text[24];
} record_t;

static record_t records[2];
static int16_t integers[50];
static char strings[50][24];
static int16_t global_number;
static uint8_t global_char;
static uint8_t global_flag;
static enumeration_t global_enum;

static enumeration_t dhrystone_func_1(uint8_t first, uint8_t second)
{
	if (first != second)
		return IDENT_1;
	global_char = first;
	return IDENT_2;
}

static uint8_t dhrystone_func_2(const char *first, const char *second)
{
	return (uint8_t)(strcmp(first, second) == 0);
}

static uint8_t dhrystone_func_3(enumeration_t value)
{
	return (uint8_t)(value == IDENT_3);
}

static enumeration_t dhrystone_proc_6(enumeration_t value)
{
	if (!dhrystone_func_3(value))
		return IDENT_4;
	switch (value) {
	case IDENT_1:
		return IDENT_1;
	case IDENT_2:
		return IDENT_2;
	case IDENT_3:
		return IDENT_3;
	case IDENT_4:
		return IDENT_4;
	default:
		return IDENT_5;
	}
}

static int16_t dhrystone_proc_7(int16_t first, int16_t second)
{
	return (int16_t)(first + second + 2);
}

static void dhrystone_proc_8(int16_t base, int16_t value)
{
	uint8_t i;

	integers[base] = value;
	integers[base + 1] = (int16_t)(integers[base] + 1);
	integers[base + 2] = integers[base + 1];
	for (i = 0; i < 4; i++)
		strings[base][i] = (char)('A' + ((value + i) % 26));
	strings[base][4] = '\0';
	global_number = (int16_t)(integers[base + 2] * 2);
}

static void dhrystone_proc_1(record_t *record)
{
	record_t *next = record->next;

	next->number = (int16_t)(record->number + 1);
	next->kind = dhrystone_proc_6(record->kind);
	strcpy(next->text, record->text);
	next->next = record;
	record->number = next->number;
}

static void dhrystone_proc_2(int16_t *value)
{
	*value = (int16_t)(*value + 7);
	if (global_char == 'A')
		*value = (int16_t)(*value - 1);
	else
		*value = (int16_t)(*value + 1);
}

static void dhrystone_proc_3(record_t **record)
{
	*record = records[0].next;
	(*record)->number = (int16_t)((*record)->number + global_number);
}

static void dhrystone_proc_4(void)
{
	global_flag = (uint8_t)(global_char == 'A');
	global_char = 'B';
}

static void dhrystone_proc_5(void)
{
	global_char = 'A';
	global_flag = 0;
}

static void initialize_data(void)
{
	uint8_t i;

	records[0].next = &records[1];
	records[0].kind = IDENT_1;
	records[0].number = 40;
	strcpy(records[0].text, "DHRYSTONE RECORD");
	records[1].next = &records[0];
	records[1].kind = IDENT_3;
	records[1].number = 20;
	strcpy(records[1].text, "INTEGER WORKLOAD");
	for (i = 0; i < 50; i++) {
		integers[i] = i;
		strings[i][0] = '\0';
	}
	global_number = 0;
	global_char = 'A';
	global_flag = 0;
	global_enum = IDENT_1;
}

int main(void)
{
	uint16_t iteration;
	uint32_t checksum = 0;
	uint32_t start, end;
	record_t *record;

	initialize_data();
	start = benchmark_read_cycles();
	for (iteration = 0; iteration < DHRYSTONE_ITERATIONS; iteration++) {
		int16_t first = 2;
		int16_t second = 3;
		int16_t third = 5;
		uint8_t index = (uint8_t)(iteration % 40);
		uint8_t char_index;

		dhrystone_proc_5();
		dhrystone_proc_4();
		global_enum = dhrystone_proc_6(IDENT_2);
		dhrystone_proc_1(&records[0]);
		dhrystone_proc_2(&first);
		dhrystone_proc_3(&record);
		third = dhrystone_proc_7(first, second);
		dhrystone_proc_8(8, third);

		for (char_index = 'A'; char_index <= 'D'; char_index++) {
			enumeration_t result = dhrystone_func_1(char_index,
								global_char);
			if (result == IDENT_1)
				global_enum = dhrystone_proc_6(global_enum);
			else
				global_number = (int16_t)(global_number + char_index);
		}

		strcpy(strings[index], "DHRYSTONE WORK");
		strings[index][14] = (char)('A' + (iteration % 26));
		strings[index][15] = '\0';
		if (dhrystone_func_2(strings[index], "DHRYSTONE WORKA"))
			global_flag = 1;
		else
			global_flag = 0;

		integers[index] = (int16_t)(integers[index] + first + third);
		checksum = (checksum * 33u) ^
			(uint16_t)records[0].number ^
			(uint16_t)records[1].number ^
			(uint16_t)integers[index] ^
			(uint16_t)global_number ^
			(uint16_t)global_enum ^
			(uint16_t)(global_flag + global_char);
	}
	end = benchmark_read_cycles();

	benchmark_report("Dhrystone-style integer benchmark",
			 (uint16_t)DHRYSTONE_ITERATIONS, start, end, checksum);
	return 0;
}
