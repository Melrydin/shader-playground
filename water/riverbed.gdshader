shader_type canvas_item;

#include "res://water/shore_field.gdshaderinc"

uniform sampler2D riverbed_texture : source_color, repeat_enable, filter_nearest;
uniform float texture_scale : hint_range(0.25, 4.0) = 1.0;
uniform float visibility : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D caustic_texture : source_color, repeat_enable, filter_nearest;
uniform sampler2D movement_noise : source_color, repeat_enable, filter_linear;
uniform float caustic_strength : hint_range(0.0, 0.2) = 0.0;
// Keep equal to shore_depth_width of the water material.
uniform float shore_depth_width : hint_range(2.0, 32.0) = 14.0;

varying vec2 world_position;
varying vec4 sprite_modulate;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	sprite_modulate = COLOR;
}

void fragment() {
	// Use the very same shoreline as the water above this layer.
	float level = TEXTURE_PIXEL_SIZE == vec2(1.0)
		? shore_preview_level(UV)
		: shore_level(world_position);
	if (level < SHORE_LINE) {
		discard;
	}
	float closeness = 1.0 - smoothstep(SHORE_LINE, SHORE_LINE + shore_depth_width, level);
	vec4 mask = vec4(vec3(closeness), 1.0);
	float depth = 1.0 - smoothstep(0.02, 0.65, mask.r);
	float bed_visibility = smoothstep(0.05, 0.85, depth) * visibility;
	vec2 size = vec2(textureSize(riverbed_texture, 0)) * texture_scale;
	vec3 bed = texture(riverbed_texture, world_position / size).rgb;
	// Caustics illuminate the bottom; surface reflections stay in the water shader.
	vec2 pixel = floor(world_position);
	vec2 motion = texture(movement_noise, pixel * 0.05 + vec2(TIME * 0.25)).rg * 0.03;
	float light = texture(caustic_texture, pixel * 0.0055 + motion).a;
	bed = min(bed + vec3(light * caustic_strength), vec3(1.0));
	COLOR = vec4(bed, mask.a * bed_visibility) * sprite_modulate;
}
