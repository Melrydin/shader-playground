shader_type canvas_item;
render_mode unshaded;

#include "res://water/shore_field.gdshaderinc"

// WaterRipples draws one quad per ring and packs the ring into its vertex colour:
// r = age 0..1, g = largest radius / RADIUS_SCALE, b = 1 for a double ring, a = seed.
const float RADIUS_SCALE = 64.0;
// Must match WaterRipples.QUAD_MARGIN.
const float QUAD_MARGIN = 3.0;

uniform vec4 ring_color : source_color = vec4(0.86, 0.94, 0.96, 0.75);
// Rings are ellipses: the top-down view squashes their height.
uniform float ring_squash : hint_range(0.3, 1.0) = 0.6;
// Pixels from the coast where rings stop.
uniform float shore_inset : hint_range(0.0, 8.0) = 1.0;
// Pixels the ring line bulges in and out, so no two rings are perfect ellipses.
uniform float ring_wobble : hint_range(0.0, 2.0) = 0.7;
// Share of the ring line that breaks up as it spreads.
uniform float ring_gaps : hint_range(0.0, 0.9) = 0.35;

varying vec4 ring;
varying vec2 world_position;
varying vec2 ring_centre;

void vertex() {
	ring = COLOR;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	float largest = ring.g * RADIUS_SCALE;
	vec2 quad_size = vec2(largest, largest * ring_squash) * 2.0 + QUAD_MARGIN * 2.0;
	// The same for all four corners, so it reaches the fragment unchanged.
	ring_centre = world_position - (UV - 0.5) * quad_size;
}

// Opacity of one ring line at `pixel`, broken and bent by the ring's seed.
float ring_line(vec2 pixel, float radius, float age, float seed) {
	vec2 delta = (pixel - floor(ring_centre + 0.5)) * vec2(1.0, 1.0 / ring_squash);
	float distance_from_centre = length(delta);
	vec2 around = distance_from_centre > 0.0 ? delta / distance_from_centre : vec2(1.0, 0.0);
	float wobble = (shore_value_noise(around * 1.7 + seed) - 0.5) * 2.0 * ring_wobble;
	float on_line = step(abs(distance_from_centre - radius - wobble * min(radius * 0.5, 1.0)), 0.55);
	// Gaps open up as the ring grows older and thinner.
	float gap_noise = shore_value_noise(around * 3.1 + vec2(seed * 1.3, age * 1.5));
	float kept = step(ring_gaps * age, gap_noise);
	// Three opacity levels instead of a smooth fade keep the ring pixel-art crisp.
	return on_line * kept * ceil((1.0 - age) * 3.0) / 3.0;
}

void fragment() {
	vec2 pixel = floor(world_position);
	if (shore_level(world_position) < shore_inset) {
		discard;
	}
	float age = ring.r;
	float largest = ring.g * RADIUS_SCALE;
	float seed = ring.a * 97.0;
	float alpha = ring_line(pixel, max(age * largest, 0.5), age, seed);
	// A splash spreads one outer ring and, a little later, a smaller inner one.
	if (ring.b > 0.5 && age > 0.25) {
		float inner_age = (age - 0.25) / 0.75;
		alpha = max(alpha, ring_line(pixel, max(inner_age * largest * 0.55, 0.5), inner_age, seed + 5.0));
	}
	if (alpha <= 0.0) {
		discard;
	}
	COLOR = vec4(ring_color.rgb, ring_color.a * alpha);
}
