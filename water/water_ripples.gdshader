shader_type canvas_item;
render_mode unshaded;

#include "res://water/shore_field.gdshaderinc"
#include "res://water/ring_line.gdshaderinc"

// WaterRipples draws one quad per ring and packs the ring into its vertex colour:
// r = age 0..1, g = largest radius / RADIUS_SCALE, b = 1 for a double ring, a = seed.
const float RADIUS_SCALE = 64.0;
// Must match WaterRipples.QUAD_MARGIN.
const float QUAD_MARGIN = 3.0;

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

void fragment() {
	vec2 pixel = floor(world_position);
	if (shore_level(world_position) < shore_inset) {
		discard;
	}
	float age = ring.r;
	float largest = ring.g * RADIUS_SCALE;
	float seed = ring.a * 97.0;
	float alpha = ring_line(pixel, ring_centre, max(age * largest, 0.5), age, seed);
	// A splash spreads one outer ring and, a little later, a smaller inner one.
	if (ring.b > 0.5 && age > 0.25) {
		float inner_age = (age - 0.25) / 0.75;
		alpha = max(alpha, ring_line(pixel, ring_centre, max(inner_age * largest * 0.55, 0.5), inner_age, seed + 5.0));
	}
	if (alpha <= 0.0) {
		discard;
	}
	COLOR = vec4(ring_color.rgb, ring_color.a * alpha);
}
