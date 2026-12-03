shader_type canvas_item;
render_mode unshaded;

#include "res://water/shore_field.gdshaderinc"
#include "res://water/ring_line.gdshaderinc"
#include "res://environment/rain_drop.gdshaderinc"

// Where each drop lands: a ring sized to the drop on water, a splash on land.
uniform vec4 splash_color : source_color = vec4(0.82, 0.88, 0.95, 0.55);
// Seconds a splash stays for the smallest and the biggest drop.
uniform vec2 splash_seconds = vec2(0.05, 0.16);
const float QUAD_MARGIN = 3.0;

varying flat vec2 landing;
varying flat vec4 impact; // x = seconds since landing, y = ring seconds, z = ring radius, w = seed
varying flat float impact_size;
varying vec2 world_position;

void vertex() {
	RainDrop drop = rain_drop(INSTANCE_ID, TIME);
	float since_landing = drop.since_start - drop.fall_seconds;
	bool active = since_landing >= 0.0 && since_landing < drop.ring_seconds;
	landing = drop.landing;
	impact = vec4(since_landing, drop.ring_seconds, drop.ring_radius, drop.seed);
	impact_size = drop.size;
	vec2 half_size = vec2(drop.ring_radius, drop.ring_radius * ring_squash) + QUAD_MARGIN;
	vec2 corner = drop.landing + (VERTEX * 2.0 - 1.0) * half_size;
	VERTEX = active ? corner : vec2(-1.0e6);
	world_position = VERTEX;
}

// Small drops leave one pixel, big ones a pair that flies apart.
float splash_alpha(vec2 pixel) {
	float lifetime = mix(splash_seconds.x, splash_seconds.y, impact_size);
	if (impact.x >= lifetime) {
		return 0.0;
	}
	vec2 offset = pixel - landing;
	if (impact_size < 0.45) {
		return offset == vec2(0.0) ? 1.0 : 0.0;
	}
	float spread = impact_size < 0.8 ? 1.0 : 2.0;
	return (offset.y == -1.0 && abs(offset.x) == spread) ? 1.0 : 0.0;
}

void fragment() {
	vec2 pixel = floor(world_position);
	if (shore_level(world_position) < shore_inset) {
		float splash = splash_alpha(pixel);
		if (splash <= 0.0) {
			discard;
		}
		COLOR = splash_color;
	} else {
		float age = impact.x / impact.y;
		float alpha = ring_line(pixel, landing, max(age * impact.z, 0.5), age, impact.w);
		if (alpha <= 0.0) {
			discard;
		}
		COLOR = vec4(ring_color.rgb, ring_color.a * alpha);
	}
}
