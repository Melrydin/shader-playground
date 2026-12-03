// One raindrop per MultiMesh instance, worked out on the GPU from the instance,
// a world cell and the time: no drop costs any CPU work. rain_drops.gdshader
// draws the falling drop, rain_impacts.gdshader its ring or splash; both include
// this file and get the same uniforms from Rain, so they agree on every drop.
//
// The visible area is cut into world cells. A cell keeps its share of the
// instances while it stays in view, so drops do not move when the camera pans.
// Each drop repeats on its own period with random size, fall distance, landing
// spot and start time, so nothing falls in step.

uniform vec2 view_origin;
uniform vec2 view_size = vec2(1280.0, 720.0);
uniform float cell_size = 96.0;
uniform float fall_speed = 420.0;
uniform vec2 fall_distance_range = vec2(60.0, 260.0);
uniform float slant = 0.12;
uniform float slant_spread = 0.04;
uniform vec2 drop_width = vec2(1.0, 4.0);
uniform vec2 drop_length = vec2(2.0, 8.0);
uniform vec2 ring_radius = vec2(1.0, 4.0);
uniform vec2 ring_seconds = vec2(0.3, 0.75);
// Must match Rain.SIZE_EXPONENT, PERIOD_SLACK and SPEED_RANGE.
const float RAIN_SIZE_EXPONENT = 2.2;
const float RAIN_PERIOD_SLACK = 0.5;
const vec2 RAIN_SPEED_RANGE = vec2(0.7, 1.15);

struct RainDrop {
	vec2 landing;
	vec2 direction;
	// 0 = drizzle droplet, 1 = the biggest drop.
	float size;
	float fall_distance;
	float speed;
	float fall_seconds;
	float ring_seconds;
	float ring_radius;
	// Seconds since the drop started falling this period; negative before.
	float since_start;
	float seed;
};

uint rain_hash(uint value) {
	value = value * 747796405u + 2891336453u;
	uint word = ((value >> ((value >> 28u) + 4u)) ^ value) * 277803737u;
	return (word >> 22u) ^ word;
}

float rain_random(uint seed, uint channel) {
	return float(rain_hash(seed ^ rain_hash(channel + 0x9E3779B9u))) / 4294967295.0;
}

// `%` is undefined for negative values in GLSL; cells left of 0 are negative.
ivec2 rain_wrap(ivec2 value, ivec2 count) {
	return ivec2(mod(vec2(value), vec2(count)));
}

ivec2 rain_cell_count() {
	return ivec2(ceil(view_size / cell_size)) + 1;
}

// The world cell an instance belongs to.
ivec2 rain_drop_cell(int drop_number) {
	ivec2 first = ivec2(floor(view_origin / cell_size));
	ivec2 count = rain_cell_count();
	int total = count.x * count.y;
	// A prime stride spreads a partial instance count over all cells.
	int slot = int((uint(drop_number % total) * 7919u) % uint(total));
	return first + rain_wrap(ivec2(slot % count.x, slot / count.x) - first, count);
}

// Which drop of its cell an instance is, the same while the cell stays in view.
uint rain_drop_identity(int drop_number, ivec2 drop_cell) {
	ivec2 count = rain_cell_count();
	uint layer = uint(drop_number / (count.x * count.y));
	return rain_hash(uint(drop_cell.x) * 73856093u ^ uint(drop_cell.y) * 19349663u ^ layer * 83492791u);
}

float rain_period() {
	float slowest = fall_speed * RAIN_SPEED_RANGE.x * 0.9;
	return fall_distance_range.y / slowest + ring_seconds.y * 1.2 + RAIN_PERIOD_SLACK;
}

RainDrop rain_drop(int drop_number, float time) {
	ivec2 drop_cell = rain_drop_cell(drop_number);
	uint identity = rain_drop_identity(drop_number, drop_cell);
	float period = rain_period();
	float clock = time + rain_random(identity, 0u) * period;
	uint seed = rain_hash(identity ^ uint(floor(clock / period)) * 2654435761u);
	RainDrop drop;
	drop.size = pow(rain_random(seed, 1u), RAIN_SIZE_EXPONENT);
	drop.fall_distance = mix(fall_distance_range.x, fall_distance_range.y, rain_random(seed, 2u));
	float spread = mix(0.9, 1.1, rain_random(seed, 3u));
	drop.speed = fall_speed * mix(RAIN_SPEED_RANGE.x, RAIN_SPEED_RANGE.y, drop.size) * spread;
	drop.fall_seconds = drop.fall_distance / drop.speed;
	float ring_spread = mix(0.8, 1.2, rain_random(seed, 4u));
	drop.ring_seconds = mix(ring_seconds.x, ring_seconds.y, drop.size) * ring_spread;
	drop.ring_radius = mix(ring_radius.x, ring_radius.y, drop.size) * mix(0.8, 1.2, rain_random(seed, 5u));
	float idle = max(period - drop.fall_seconds - drop.ring_seconds, 0.0);
	drop.since_start = mod(clock, period) - rain_random(seed, 6u) * idle;
	vec2 spot = vec2(rain_random(seed, 7u), rain_random(seed, 8u));
	drop.landing = floor((vec2(drop_cell) + spot) * cell_size);
	float drift = slant + (rain_random(seed, 9u) * 2.0 - 1.0) * slant_spread;
	drop.direction = normalize(vec2(drift, 1.0));
	drop.seed = rain_random(seed, 10u) * 97.0;
	return drop;
}
