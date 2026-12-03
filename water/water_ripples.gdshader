shader_type canvas_item;
render_mode unshaded;

#include "res://water/shore_field.gdshaderinc"

const int MAXIMUM_RIPPLES = 32;

uniform vec4 ring_color : source_color = vec4(0.86, 0.94, 0.96, 0.75);
// Rings are ellipses: the top-down view squashes their height.
uniform float ring_squash : hint_range(0.3, 1.0) = 0.6;
// Pixels from the coast where rings stop.
uniform float shore_inset : hint_range(0.0, 8.0) = 1.0;

group_uniforms single_rings;
// Set every frame by WaterRipples: xy = centre, z = age 0..1, w = largest radius.
uniform vec4 ripples[MAXIMUM_RIPPLES];
uniform int ripple_count = 0;
group_uniforms;

group_uniforms rain;
// Each cell holds at most one raindrop ring at a time.
uniform float rain_cell_size : hint_range(6.0, 64.0) = 18.0;
uniform float rain_ring_radius : hint_range(1.0, 12.0) = 4.0;
uniform float rain_rings_per_second : hint_range(0.1, 4.0) = 1.2;
group_uniforms;

// Set by Rain; 0 = dry.
global uniform float global_rain_intensity;

varying vec2 world_position;

float ring_hash(vec2 p) {
	return shore_hash(p + vec2(0.37, 0.71));
}

// Opacity of a ring at `pixel`: one line of whole pixels, fading with age.
float ring_alpha(vec2 pixel, vec2 centre, float radius, float age) {
	vec2 delta = (pixel - floor(centre)) * vec2(1.0, 1.0 / ring_squash);
	float on_line = step(abs(length(delta) - radius), 0.55);
	// Three opacity levels instead of a smooth fade keep the ring pixel-art crisp.
	return on_line * ceil((1.0 - age) * 3.0) / 3.0;
}

// A splash spreads one outer ring and, a little later, a smaller inner one.
float splash_alpha(vec2 pixel, vec2 centre, float largest_radius, float age) {
	float outer = ring_alpha(pixel, centre, max(age * largest_radius, 1.0), age);
	float inner_age = clamp((age - 0.25) / 0.75, 0.0, 1.0);
	float inner = age > 0.25
		? ring_alpha(pixel, centre, max(inner_age * largest_radius * 0.55, 1.0), inner_age)
		: 0.0;
	return max(outer, inner);
}

float rain_alpha(vec2 pixel) {
	if (global_rain_intensity <= 0.0) {
		return 0.0;
	}
	vec2 cell = floor(pixel / rain_cell_size);
	float clock = TIME * rain_rings_per_second + ring_hash(cell) * 17.0;
	float cycle = floor(clock);
	if (ring_hash(cell + cycle * vec2(1.7, 3.1)) > global_rain_intensity) {
		return 0.0;
	}
	// Keeps the whole ring inside its cell, so no neighbour cell has to be checked.
	float margin = rain_ring_radius / ring_squash + 1.0;
	vec2 spot = vec2(ring_hash(cell + cycle * 0.13), ring_hash(cell - cycle * 0.29));
	vec2 centre = cell * rain_cell_size + margin + spot * (rain_cell_size - margin * 2.0);
	float age = fract(clock);
	return ring_alpha(pixel, centre, max(age * rain_ring_radius, 0.5), age) * 0.8;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 pixel = floor(world_position);
	if (shore_level(world_position) < shore_inset) {
		discard;
	}
	float alpha = rain_alpha(pixel);
	for (int index = 0; index < ripple_count; index++) {
		vec4 ripple = ripples[index];
		alpha = max(alpha, splash_alpha(pixel, ripple.xy, ripple.w, ripple.z));
	}
	if (alpha <= 0.0) {
		discard;
	}
	COLOR = vec4(ring_color.rgb, ring_color.a * alpha);
}
