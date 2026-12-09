/* Starfall: a small MiSTeRocket side-scrolling shooter.
 *
 * Controls: arrows or WASD to move, Space or controller A/B to fire.
 * With GAME_METRICS=1, press M to show or hide measured CPU cycles per
 * game update. The cycle counter is provided by mremu with --semihost.
 * Define STARFALL_BENCHMARK=1 for a deterministic headless benchmark run.
 *
 * Build with either:
 *   r88-elf-gcc -O2 -DGAME_METRICS=1 -o starfall.elf examples/starfall.c
 *   clang --target=r88 -O2 -DGAME_METRICS=1 -o starfall.elf examples/starfall.c
 */

#include <stdint.h>
#include <misterocket/sdk.h>

/* The assembly entry consumes attr and pal in R1/R2. The leading byte
 * fills A so the normal C ABI puts those arguments in the expected places. */
extern void spr_set_from_c(uint8_t unused, uint16_t sprite, uint16_t x,
			   uint16_t y, uint16_t gfx, uint8_t attr,
			   uint8_t pal) __asm__("spr_set");

#ifndef GAME_METRICS
#define GAME_METRICS 0
#endif

#ifndef STARFALL_BENCHMARK
#define STARFALL_BENCHMARK 0
#endif

#if STARFALL_BENCHMARK
#include "benchmark.h"

#ifndef STARFALL_BENCHMARK_FRAMES
#define STARFALL_BENCHMARK_FRAMES 512
#endif

#if STARFALL_BENCHMARK_FRAMES < 1 || STARFALL_BENCHMARK_FRAMES > 65535
#error "STARFALL_BENCHMARK_FRAMES must be between 1 and 65535"
#endif
#endif

#define PLAYER_SPRITE 0
#define ENEMY_BASE    1
#define SHOT_BASE     (ENEMY_BASE + ENEMY_COUNT)
#define STAR_BASE     (SHOT_BASE + SHOT_COUNT)
#define ENEMY_COUNT   6
#define SHOT_COUNT    4
#define STAR_COUNT    10
#define GFX_VRAM      0x1E000UL
#define GAME_TOP      20
#define GAME_BOTTOM   216

typedef struct {
	int16_t x;
	int16_t y;
	int8_t dy;
	uint8_t active;
} object_t;

typedef struct {
	uint8_t body[8];
	uint8_t accent[8];
	uint8_t body_color;
	uint8_t accent_color;
} sprite_art_t;

static const sprite_art_t sprite_art[4] = {
	{{0x10, 0x38, 0x7C, 0xFE, 0x7C, 0x38, 0x54, 0x44},
	 {0x00, 0x10, 0x28, 0x44, 0x00, 0x10, 0x00, 0x00}, 2, 1},
	{{0x3C, 0x7E, 0xDB, 0xFF, 0xFF, 0x24, 0x5A, 0xA5},
	 {0x00, 0x00, 0x24, 0x00, 0x00, 0x00, 0x00, 0x00}, 3, 4},
	{{0x00, 0x00, 0x18, 0x3C, 0x3C, 0x18, 0x00, 0x00},
	 {0x00, 0x00, 0x00, 0x18, 0x18, 0x00, 0x00, 0x00}, 5, 1},
	{{0x00, 0x10, 0x00, 0x44, 0x10, 0x00, 0x00, 0x00},
	 {0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00}, 6, 6}
};

static const uint8_t palette[7][3] = {
	{0x03, 0x05, 0x18}, /* backdrop */
	{0xFF, 0xFF, 0xFF}, /* ship highlight */
	{0x20, 0xD8, 0xFF}, /* ship */
	{0xFF, 0x40, 0x30}, /* enemy */
	{0xFF, 0xD0, 0x30}, /* enemy highlight */
	{0xA0, 0xFF, 0x50}, /* shot */
	{0x55, 0x75, 0xB0}  /* stars */
};

static object_t enemies[ENEMY_COUNT];
static object_t shots[SHOT_COUNT];
static object_t stars[STAR_COUNT];
static int16_t player_x;
static int16_t player_y;
static uint16_t score;
static uint16_t kills;
static uint16_t frame_number;
static uint8_t lives;
static uint8_t spawn_countdown;
static uint8_t shot_cooldown;
static uint8_t invulnerable;

enum { TITLE_SCREEN, PLAYING, GAME_OVER };
static uint8_t game_state = TITLE_SCREEN;

#if GAME_METRICS
static uint8_t metrics_visible = 1;
static uint8_t metrics_available = 1;
static uint8_t metric_samples;
static uint32_t metric_total;

static uint32_t read_cycle_counter(void)
{
	uint32_t cycles = MR_IO8(0xFEF4);
	cycles |= (uint32_t)MR_IO8(0xFEF5) << 8;
	cycles |= (uint32_t)MR_IO8(0xFEF6) << 16;
	cycles |= (uint32_t)MR_IO8(0xFEF7) << 24;
	return cycles;
}
#endif

static void set_palette(void)
{
	uint8_t i;

	for (i = 0; i < 7; i++)
		pal_set(i, palette[i]);
}

static void upload_sprite_art(void)
{
	uint8_t pixels[4 * 64];
	uint8_t art, row, col;
	uint8_t *out = pixels;

	for (art = 0; art < 4; art++) {
		for (row = 0; row < 8; row++) {
			for (col = 0; col < 8; col++) {
				uint8_t bit = (uint8_t)(0x80u >> col);
				uint8_t color = 0;

				if (sprite_art[art].body[row] & bit)
					color = sprite_art[art].body_color;
				if (sprite_art[art].accent[row] & bit)
					color = sprite_art[art].accent_color;
				*out++ = color;
			}
		}
	}
	vram_write_at(GFX_VRAM, pixels, sizeof pixels);
}

static void hide_objects(void)
{
	uint8_t i;

	for (i = 0; i < ENEMY_COUNT; i++)
		spr_hide((uint16_t)(ENEMY_BASE + i));
	for (i = 0; i < SHOT_COUNT; i++)
		spr_hide((uint16_t)(SHOT_BASE + i));
}

static void start_game(void)
{
	uint8_t i;

	score = 0;
	kills = 0;
	lives = 3;
	frame_number = 0;
	spawn_countdown = 20;
	shot_cooldown = 0;
	invulnerable = 0;
	player_x = 24;
	player_y = 116;
	for (i = 0; i < ENEMY_COUNT; i++)
		enemies[i].active = 0;
	for (i = 0; i < SHOT_COUNT; i++)
		shots[i].active = 0;
	hide_objects();
	game_state = PLAYING;
	text_clear();
}

static void initialize_game(void)
{
	uint8_t i;

	set_palette();
	upload_sprite_art();
	text_init();
	sprites_on();
	spr_hide_all();

	for (i = 0; i < STAR_COUNT; i++) {
		stars[i].x = (int16_t)(rand_below(160) * 2);
		stars[i].y = (int16_t)(24 + rand_below(200));
		stars[i].active = 1;
	}
	player_x = 24;
	player_y = 116;
}

static void move_stars(void)
{
	uint8_t i;

	for (i = 0; i < STAR_COUNT; i++) {
		stars[i].x -= (i & 1) ? 2 : 1;
		if (stars[i].x < -8) {
			stars[i].x = (int16_t)(SCREEN_WIDTH + rand_below(60));
			stars[i].y = (int16_t)(24 + rand_below(200));
		}
	}
}

static void spawn_enemy(void)
{
	uint8_t i;

	for (i = 0; i < ENEMY_COUNT; i++) {
		if (!enemies[i].active) {
			enemies[i].x = SCREEN_WIDTH;
			enemies[i].y = (int16_t)(GAME_TOP + rand_below(185));
			enemies[i].dy = (rand_below(2) == 0) ? -1 : 1;
			enemies[i].active = 1;
			return;
		}
	}
}

static void fire_shot(void)
{
	uint8_t i;

	if (shot_cooldown)
		return;
	for (i = 0; i < SHOT_COUNT; i++) {
		if (!shots[i].active) {
			shots[i].x = player_x + 8;
			shots[i].y = player_y;
			shots[i].active = 1;
			shot_cooldown = 8;
			return;
		}
	}
}

static uint8_t overlaps(int16_t ax, int16_t ay, int16_t bx, int16_t by)
{
	return (uint8_t)(ax + 8 > bx && ax < bx + 8 &&
			 ay + 8 > by && ay < by + 8);
}

static void damage_player(void)
{
	if (invulnerable)
		return;
	if (lives)
		lives--;
	invulnerable = 50;
	if (!lives)
		game_state = GAME_OVER;
}

static void update_playing(uint8_t buttons, uint8_t key)
{
	uint8_t i, j;
	uint8_t move_up = (uint8_t)((buttons & JOY_UP) ||
		key_held(0x75, true) || key_held(0x1D, false));
	uint8_t move_down = (uint8_t)((buttons & JOY_DOWN) ||
		key_held(0x72, true) || key_held(0x1B, false));
	uint8_t move_left = (uint8_t)((buttons & JOY_LEFT) ||
		key_held(0x6B, true) || key_held(0x1C, false));
	uint8_t move_right = (uint8_t)((buttons & JOY_RIGHT) ||
		key_held(0x74, true) || key_held(0x23, false));
	uint8_t fire = (uint8_t)((buttons & (JOY_A | JOY_B)) ||
		key_held(0x29, false) || key == ' ');
	uint8_t enemy_speed = 1;

	if (move_up && player_y > GAME_TOP)
		player_y -= 2;
	if (move_down && player_y < GAME_BOTTOM)
		player_y += 2;
	if (move_left && player_x > 16)
		player_x -= 2;
	if (move_right && player_x < 72)
		player_x += 2;
	if (fire)
		fire_shot();
	if (shot_cooldown)
		shot_cooldown--;
	if (invulnerable)
		invulnerable--;

	if (kills >= 24)
		enemy_speed = 4;
	else if (kills >= 12)
		enemy_speed = 3;
	else if (kills >= 5)
		enemy_speed = 2;

	if (spawn_countdown)
		spawn_countdown--;
	else {
		spawn_enemy();
		spawn_countdown = 30;
	}

	for (i = 0; i < ENEMY_COUNT; i++) {
		object_t *enemy = &enemies[i];
		if (!enemy->active)
			continue;
		enemy->x -= enemy_speed;
		enemy->y += enemy->dy;
		if (enemy->y < GAME_TOP) {
			enemy->y = GAME_TOP;
			enemy->dy = 1;
		} else if (enemy->y > GAME_BOTTOM) {
			enemy->y = GAME_BOTTOM;
			enemy->dy = -1;
		}
		if (enemy->x < -8) {
			enemy->active = 0;
			damage_player();
			continue;
		}
		if (overlaps(player_x, player_y, enemy->x, enemy->y)) {
			enemy->active = 0;
			damage_player();
		}
	}

	for (i = 0; i < SHOT_COUNT; i++) {
		object_t *shot = &shots[i];
		if (!shot->active)
			continue;
		shot->x += 4;
		if (shot->x >= SCREEN_WIDTH) {
			shot->active = 0;
			continue;
		}
		for (j = 0; j < ENEMY_COUNT; j++) {
			if (enemies[j].active &&
			    overlaps(shot->x, shot->y, enemies[j].x, enemies[j].y)) {
				shot->active = 0;
				enemies[j].active = 0;
				score += 10;
				kills++;
				break;
			}
		}
	}
}

static void draw_sprite(uint16_t id, int16_t x, int16_t y, uint8_t art)
{
	uint16_t gfx = (uint16_t)(GFX_VRAM / 32 + art * 2);

	if (x < -7 || x >= SCREEN_WIDTH || y < -7 || y >= SCREEN_HEIGHT) {
		spr_hide(id);
		return;
	}
	spr_set_from_c(0, id, (uint16_t)x, (uint16_t)y, gfx, SPR_8BPP,
		       (uint8_t)(SPR_FRONT | SPR_ON));
}

static void draw_scene(void)
{
	uint8_t i;

	for (i = 0; i < STAR_COUNT; i++)
		draw_sprite((uint16_t)(STAR_BASE + i), stars[i].x, stars[i].y, 3);

	if (game_state == PLAYING && invulnerable && (frame_number & 4)) {
		spr_hide(PLAYER_SPRITE);
	} else {
		draw_sprite(PLAYER_SPRITE, player_x, player_y, 0);
	}

	for (i = 0; i < ENEMY_COUNT; i++) {
		if (enemies[i].active)
			draw_sprite((uint16_t)(ENEMY_BASE + i), enemies[i].x,
				    enemies[i].y, 1);
		else
			spr_hide((uint16_t)(ENEMY_BASE + i));
	}
	for (i = 0; i < SHOT_COUNT; i++) {
		if (shots[i].active)
			draw_sprite((uint16_t)(SHOT_BASE + i), shots[i].x,
				    shots[i].y, 2);
		else
			spr_hide((uint16_t)(SHOT_BASE + i));
	}
}

static void draw_hud(void)
{
	text_set_color(15);
	text_at(0, 0);
	text_print("STARFALL  SCORE ");
	text_dec16(score);
	text_print("  HULL ");
	text_dec8(lives);
	text_print("  WAVE ");
	text_dec8((uint8_t)(1 + kills / 8));
	text_print("       ");
	text_at(0, 29);
	text_print("ARROWS/WASD MOVE   SPACE/A FIRE");
}

#if !STARFALL_BENCHMARK
static void draw_title(void)
{
	text_at(12, 10);
	text_print("STARFALL");
	text_at(7, 13);
	text_print("A SIDE-SCROLLING SHOOTER");
	text_at(5, 16);
	text_print("ARROWS OR WASD TO MOVE");
	text_at(7, 18);
	text_print("SPACE OR A/B TO FIRE");
	text_at(9, 21);
	text_print("PRESS START OR ENTER");
}

static void draw_game_over(void)
{
	text_at(13, 12);
	text_print("SHIP LOST");
	text_at(8, 15);
	text_print("FINAL SCORE ");
	text_dec16(score);
	text_at(8, 18);
	text_print("PRESS START TO RETRY");
}
#endif

#if STARFALL_BENCHMARK
static uint8_t benchmark_buttons(uint16_t iteration)
{
	uint8_t buttons = JOY_A;

	switch ((iteration >> 5) & 3) {
	case 0:
		buttons |= JOY_RIGHT;
		break;
	case 1:
		buttons |= JOY_DOWN;
		break;
	case 2:
		buttons |= JOY_LEFT;
		break;
	default:
		buttons |= JOY_UP;
		break;
	}
	return buttons;
}

static uint32_t benchmark_mix(uint32_t checksum, uint16_t value)
{
	return ((checksum << 5) | (checksum >> 27)) ^ value;
}

static uint32_t benchmark_checksum(void)
{
	uint32_t checksum = 0x53544152UL;
	uint8_t i;

	checksum = benchmark_mix(checksum, score);
	checksum = benchmark_mix(checksum, kills);
	checksum = benchmark_mix(checksum, frame_number);
	checksum = benchmark_mix(checksum, (uint16_t)player_x);
	checksum = benchmark_mix(checksum, (uint16_t)player_y);
	checksum = benchmark_mix(checksum, lives);
	checksum = benchmark_mix(checksum, spawn_countdown);
	checksum = benchmark_mix(checksum, shot_cooldown);
	checksum = benchmark_mix(checksum, invulnerable);
	checksum = benchmark_mix(checksum, game_state);
	for (i = 0; i < ENEMY_COUNT; i++) {
		checksum = benchmark_mix(checksum, (uint16_t)enemies[i].x);
		checksum = benchmark_mix(checksum, (uint16_t)enemies[i].y);
		checksum = benchmark_mix(checksum, (uint8_t)enemies[i].dy);
		checksum = benchmark_mix(checksum, enemies[i].active);
	}
	for (i = 0; i < SHOT_COUNT; i++) {
		checksum = benchmark_mix(checksum, (uint16_t)shots[i].x);
		checksum = benchmark_mix(checksum, (uint16_t)shots[i].y);
		checksum = benchmark_mix(checksum, shots[i].active);
	}
	for (i = 0; i < STAR_COUNT; i++) {
		checksum = benchmark_mix(checksum, (uint16_t)stars[i].x);
		checksum = benchmark_mix(checksum, (uint16_t)stars[i].y);
	}
	return checksum;
}

static int run_benchmark(void)
{
	uint16_t iteration;
	uint32_t start, end;

	initialize_game();
	start_game();
	start = benchmark_read_cycles();
	for (iteration = 0; iteration < STARFALL_BENCHMARK_FRAMES;
	     iteration++) {
		frame_number++;
		move_stars();
		update_playing(benchmark_buttons(iteration), 0);
		draw_scene();
		draw_hud();
	}
	end = benchmark_read_cycles();
	benchmark_report("Starfall game benchmark",
			 (uint16_t)STARFALL_BENCHMARK_FRAMES,
			 start, end, benchmark_checksum());
	return 0;
}
#endif

#if GAME_METRICS
static void clear_metrics_line(void)
{
	text_at(0, 1);
	text_print("                                        ");
}

static void draw_metrics(uint16_t cycles_per_update)
{
	text_at(0, 1);
	text_print("CPU CYC/UPDATE ");
	if (metrics_available)
		text_dec16(cycles_per_update);
	else
		text_print("N/A");
	text_print("  M: HIDE       ");
}
#endif

int main(void)
{
#if STARFALL_BENCHMARK
	return run_benchmark();
#else
	uint8_t key;
	uint8_t buttons;

	initialize_game();
	text_set_color(15);
	draw_title();
#if GAME_METRICS
	draw_metrics(0);
#endif

	for (;;) {
#if GAME_METRICS
		uint32_t cycle_start = 0;
#endif

		wait_frame();
		input_update();
		key = key_get();
		buttons = joy_held[0];
		frame_number++;

#if GAME_METRICS
		if (key == 'm' || key == 'M') {
			metrics_visible = !metrics_visible;
			metric_samples = 0;
			metric_total = 0;
			clear_metrics_line();
			if (metrics_visible)
				draw_metrics(0);
		}
		if (metrics_visible && metrics_available)
			cycle_start = read_cycle_counter();
#endif

		move_stars();
		if (game_state == TITLE_SCREEN) {
			draw_scene();
			draw_title();
			if ((joy_pressed[0] & (JOY_A | JOY_B)) ||
			    (joy_pressed[1] & JOY_START) ||
			    key == KEY_ENTER || key == ' ')
				start_game();
		} else if (game_state == PLAYING) {
			update_playing(buttons, key);
			draw_scene();
			draw_hud();
			if (game_state == GAME_OVER)
				draw_game_over();
		} else {
			draw_scene();
			draw_hud();
			draw_game_over();
			if ((joy_pressed[0] & (JOY_A | JOY_B)) ||
			    (joy_pressed[1] & JOY_START) ||
			    key == KEY_ENTER || key == ' ')
				start_game();
		}

#if GAME_METRICS
		if (metrics_visible && metrics_available) {
			uint32_t cycle_end = read_cycle_counter();
			if (cycle_end == 0) {
				metrics_available = 0;
				draw_metrics(0);
			} else if (metrics_available) {
				metric_total += cycle_end - cycle_start;
				metric_samples++;
				if (metric_samples == 64) {
					draw_metrics((uint16_t)(metric_total >> 6));
					metric_total = 0;
					metric_samples = 0;
				}
			}
		}
#endif
	}
#endif
}
