shader_type canvas_item;
render_mode blend_mul;

#include "res://water/shore_field.gdshaderinc"

// Wet ground along the water. The layer multiplies the terrain below it, so dirt,
// sand and grass keep their own texture and simply become darker and wetter
// towards the water. Steps are dithered for the ragged edge of the terrain art.
uniform vec4 wet_tint : source_color = vec4(0.62, 0.6, 0.68, 1.0);
// Width of the wet band on land, in pixels.
uniform float wet_width : hint_range(0.0, 16.0) = 6.0;
uniform float wet_width_variation : hint_range(0.0, 8.0) = 1.5;
// Darkening continues under the shallow water, so the bottom looks wet there too.
uniform float under_water_width : hint_range(0.0, 24.0) = 14.0;
// Number of darkness steps and how ragged the transitions are.
uniform int steps : hint_range(1, 4) = 1;
uniform float edge_dither : hint_range(0.0, 1.0) = 0.5;

varying vec2 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 pixel = floor(world_position);
	float level = TEXTURE_PIXEL_SIZE == vec2(1.0)
		? shore_preview_level(UV)
		: shore_level(world_position);
	float width = max(1.0, wet_width
		+ shore_wobble(world_position * 1.7 + vec2(13.0, 7.0)) * wet_width_variation);
	// 0 at the land side of the band, 1 at the waterline and below the water.
	float wetness = level >= SHORE_LINE
		? 1.0 - smoothstep(under_water_width * 0.6, under_water_width, level)
		: clamp(1.0 + level / width, 0.0, 1.0);
	float dither = (hash(pixel) - 0.5) * edge_dither;
	float stepped = clamp(floor((wetness + dither) * float(steps) + 0.5) / float(steps), 0.0, 1.0);
	if (stepped <= 0.0) {
		discard;
	}
	COLOR = vec4(mix(vec3(1.0), wet_tint.rgb, stepped), 1.0);
}
