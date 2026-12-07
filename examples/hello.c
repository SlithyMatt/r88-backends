/* Hello, World! for MiSTeRocket, in C: a port of the MiSTeRocket
   repository's demo/hello.asm, which draws the same screen.

   It shows three lines of text in the middle of the screen:
     - "Hello, World!" changes color every 8 frames, which shows that the
       frame interrupt and palette writes are working;
     - every new button press on any controller, and every key press on the
       keyboard, changes the background color, which shows that input is
       working.

   It uses the SDK through libmisterocket: the frame interrupt (which crt0's
   board init turns on), the text layer and input. The text layer is
   scrolled 4 pixels so that each line is centered.

     r88-elf-gcc -O2 -o hello.elf hello.c        (or clang --target=r88)
     r88-elf-objcopy -O binary hello.elf hello.R88 */

#include <stdint.h>
#include <misterocket/sdk.h>

/* Palette indexes. The background is the backdrop (VRAM is clear, so layer
   0 draws nothing); text in palette offset n uses index n * 16 + 1. */
#define BG_COLOR    0
#define TITLE_PAL   0                   /* index 1 */
#define TEXT_PAL    1                   /* index 17 */
#define TITLE_COLOR (TITLE_PAL * 16 + 1)
#define TEXT_COLOR  (TEXT_PAL * 16 + 1)

static const uint8_t white[3] = {0xFF, 0xFF, 0xFF};

/* red, green, blue, unused */
static const uint8_t bg_colors[8][4] = {
	{0x00, 0x00, 0x60}, /* dark blue */
	{0x00, 0x40, 0x00}, /* dark green */
	{0x50, 0x00, 0x00}, /* dark red */
	{0x40, 0x00, 0x50}, /* purple */
	{0x00, 0x40, 0x50}, /* teal */
	{0x50, 0x30, 0x00}, /* brown */
	{0x30, 0x30, 0x30}, /* grey */
	{0x00, 0x00, 0x00}, /* black */
};

static const uint8_t rainbow[16][4] = {
	{0xFF, 0x00, 0x00}, {0xFF, 0x60, 0x00}, {0xFF, 0xC0, 0x00}, {0xC0, 0xFF, 0x00},
	{0x60, 0xFF, 0x00}, {0x00, 0xFF, 0x00}, {0x00, 0xFF, 0x60}, {0x00, 0xFF, 0xC0},
	{0x00, 0xC0, 0xFF}, {0x00, 0x60, 0xFF}, {0x00, 0x00, 0xFF}, {0x60, 0x00, 0xFF},
	{0xC0, 0x00, 0xFF}, {0xFF, 0x00, 0xC0}, {0xFF, 0x00, 0x60}, {0xFF, 0x40, 0x40},
};

static uint8_t bg_index;                /* background color, 0-7 */

static void print(const char *s, uint8_t col, uint8_t row, uint8_t pal)
{
	text_set_color(pal);
	text_at(col, row);
	text_print(s);
}

static void set_background(void)
{
	pal_set(BG_COLOR, bg_colors[bg_index]);
}

static void set_title_color(void)
{
	pal_set(TITLE_COLOR, rainbow[(uint8_t)frames / 8 % 16]);
}

static void next_background(void)
{
	bg_index = (bg_index + 1) & 7;
	set_background();
}

int main(void)
{
	uint8_t keys_seen;

	text_init();
	layer_scroll(TEXT_LAYER, TEXT_MAP_W * 8 - 4, 0);  /* text columns are 8 pixels: move them 4 right */
	set_background();
	set_title_color();
	pal_set(TEXT_COLOR, white);

	print("MiSTeRocket", 14, 11, TEXT_PAL);            /* x = 116, y = 88 */
	print("Hello, World!", 13, 14, TITLE_PAL);         /* x = 108, y = 112 */
	print("Press a button or key", 9, 17, TEXT_PAL);   /* x = 76, y = 136 */
	keys_seen = key_presses;

	for (;;) {
		uint8_t pressed = 0;

		wait_frame();
		set_title_color();
		input_update();
		for (uint8_t i = 0; i < sizeof joy_pressed; i++)
			pressed |= joy_pressed[i];  /* a new press of any button on any controller */
		if (pressed)
			next_background();
		while (keys_seen != key_presses) {  /* and one step for each key pressed */
			keys_seen++;
			next_background();
		}
	}
}
