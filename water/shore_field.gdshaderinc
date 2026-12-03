// Shared shoreline for water, riverbed and beach. All three layers read the same
// global values, so the contour always lines up.
//
// shore_field (written by shore_field.gd): a few texels per world cell. R = signed
// distance of the texel centre to the coast in pixels (128 = coast, +4 per pixel
// into the water), G = ground of the cell * 64. shore_field_origin is the top left corner of texel (0, 0).
// All distances below are in pixels: positive in the water, negative on land.
global uniform sampler2D shore_field;
global uniform vec2 shore_field_origin;
global uniform vec2 shore_field_size;
global uniform float shore_texel_size;
// Irregular coastline: procedural world-space noise shifts the contour in and out
// by up to shore_roughness pixels; shore_noise_scale sets the size of the bays.
global uniform float shore_roughness;
global uniform float shore_noise_scale;

const float SHORE_LINE = 0.0;

vec4 shore_texel(vec2 texel) {
	ivec2 index = ivec2(clamp(texel, vec2(0.0), shore_field_size - 1.0));
	return texelFetch(shore_field, index, 0);
}

float shore_texel_distance(vec2 texel) {
	return (shore_texel(texel).r * 255.0 - 128.0) / 4.0;
}

// Signed distance to the cell coast, interpolated between texel centres.
float shore_water(vec2 world) {
	vec2 p = (world - shore_field_origin) / shore_texel_size - 0.5;
	vec2 base = floor(p);
	vec2 f = p - base;
	float a = shore_texel_distance(base);
	float b = shore_texel_distance(base + vec2(1.0, 0.0));
	float c = shore_texel_distance(base + vec2(0.0, 1.0));
	float d = shore_texel_distance(base + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float shore_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float shore_value_noise(vec2 p) {
	vec2 base = floor(p);
	vec2 f = p - base;
	f = f * f * (3.0 - 2.0 * f);
	float a = shore_hash(base);
	float b = shore_hash(base + vec2(1.0, 0.0));
	float c = shore_hash(base + vec2(0.0, 1.0));
	float d = shore_hash(base + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// About -1 .. 1, two octaves for bays and small notches.
float shore_wobble(vec2 world) {
	vec2 p = world * shore_noise_scale;
	float large = shore_value_noise(p);
	float small = shore_value_noise(p * 2.7 + vec2(17.3, 41.9));
	return (large * 0.65 + small * 0.35) * 2.0 - 1.0;
}

// Ground next to the shore at this position: 0 = dirt, 1 = sand, 2 = grass.
int shore_ground(vec2 world) {
	vec2 texel = floor((world - shore_field_origin) / shore_texel_size);
	return int(round(shore_texel(texel).g * 255.0 / 64.0));
}

// Static signed shore distance of a pixel in pixels: above 0 is water.
float shore_level(vec2 world) {
	vec2 pixel = floor(world) + 0.5;
	return shore_water(pixel) + shore_wobble(pixel) * shore_roughness;
}

// The Material Inspector has no world grid. Use a sample shoreline on its ColorRect.
float shore_preview_level(vec2 uv) {
	return (uv.x - 0.34) * 112.0 - sin(uv.y * TAU) * 4.0;
}
