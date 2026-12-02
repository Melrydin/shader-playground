shader_type canvas_item;
render_mode blend_mix;

#include "res://water/shore_field.gdshaderinc"

// Port of jess-hammer's MIT VisualShader. See LICENSE-pixel-water.txt.
// Reference effects with an optional depth opacity; GLES-compatible a*b+c.
uniform vec4 water_color : source_color = vec4(0.552941, 0.549020, 0.552941, 0.796078);
uniform float deep_water_opacity : hint_range(0.0, 1.0) = 0.0;
// Light tint in the shallow shore band; alpha 0 disables it.
uniform vec4 shallow_color : source_color = vec4(0.62, 0.62, 0.54, 0.0);
uniform float shallow_start : hint_range(0.0, 1.0) = 0.25;
uniform float shallow_end : hint_range(0.0, 1.0) = 0.7;
uniform float caustic_texture_scale = 0.0055;
uniform float movement_speed = 0.25;
uniform float movement_scale = 0.05;
uniform sampler2D movement_noise : source_color, repeat_enable, filter_linear;
uniform float movement_strength = 0.03;
uniform sampler2D caustic_texture : source_color, filter_nearest, repeat_enable;
uniform vec4 caustic_color : source_color = vec4(0.6, 0.878431, 0.878431, 0.321569);
uniform sampler2D highlight_texture : source_color, filter_nearest, repeat_enable;
uniform vec4 highlight_color : source_color = vec4(1.0, 1.0, 1.0, 0.792157);
uniform float random_fade_speed = 0.03;
uniform float random_fade_scale = 0.001;
uniform sampler2D random_fade_noise : source_color, repeat_enable, filter_linear;
uniform float random_fade_strength = 0.6;
uniform float specular_scale = 0.007;
uniform float specular_speed = 0.03;
uniform sampler2D specular_noise_1 : source_color, repeat_enable, filter_linear;
uniform sampler2D specular_noise_2 : source_color, repeat_enable, filter_linear;
uniform float specular_threshold = 0.15;
uniform vec4 specular_color : source_color = vec4(1.0, 1.0, 1.0, 0.843137);
uniform vec4 foam_color : source_color = vec4(1.0);
uniform float foam_wave_speed = 5.0;
uniform float foam_noise_scale = 0.00008;
uniform sampler2D foam_noise : source_color, filter_nearest, repeat_enable;
uniform float foam_noise_amount = 0.8;
uniform float foam_frequency = 18.0;
uniform float foam_quantize_amount = 3.5;
uniform float animation_speed : hint_range(0.0, 2.0) = 1.0;
// The shoreline comes from shore_field.gdshaderinc. Waves move the water edge
// a little over the beach; shore_depth_width is the shallow band in pixels.
uniform float shore_depth_width : hint_range(2.0, 32.0) = 14.0;
uniform float wave_reach : hint_range(0.0, 4.0) = 1.5;
uniform float wave_speed : hint_range(0.0, 4.0) = 0.8;

varying vec2 world_position;
varying vec4 sprite_modulate;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	sprite_modulate = COLOR;
}

void fragment() {
	vec2 pixel = floor(world_position);
	float time = TIME * animation_speed;
	float shore_wave = sin(time * wave_speed + shore_wobble(pixel * 0.5) * 12.0) * wave_reach;
	float level = shore_level(world_position) + shore_wave;
	if (level < SHORE_LINE) {
		discard;
	}
	// Same meaning as the former mask: r = closeness to the shore, a = coverage.
	float closeness = 1.0 - smoothstep(SHORE_LINE, SHORE_LINE + shore_depth_width, level);
	vec4 mask = vec4(vec3(closeness), 1.0) * sprite_modulate;
	vec2 movement_uv = vec2(time * movement_speed) + pixel * movement_scale;
	vec2 movement = texture(movement_noise, movement_uv).rg * movement_strength;
	vec2 caustic_uv = pixel * caustic_texture_scale + movement;
	vec4 caustics = texture(caustic_texture, caustic_uv) * caustic_color;
	vec4 highlights = texture(highlight_texture, caustic_uv) * highlight_color;
	vec4 light = mix(caustics, highlights, highlights.a);
	float fade = texture(random_fade_noise,
		vec2(time * random_fade_speed) + world_position * random_fade_scale).r;
	light.a *= fade * random_fade_strength;

	vec2 specular_uv = pixel * specular_scale;
	float noise_1 = texture(specular_noise_1, specular_uv - vec2(time * specular_speed)).r;
	float noise_2 = texture(specular_noise_2, specular_uv + vec2(time * specular_speed)).r;
	float overlay = noise_1 < 0.5 ? 2.0 * noise_1 * noise_2
		: 1.0 - 2.0 * (1.0 - noise_1) * (1.0 - noise_2);
	vec4 sparkle = step(overlay, specular_threshold) * specular_color;
	sparkle.a *= ceil(light.a);
	light = mix(light, sparkle, sparkle.a);
	vec4 color = mix(water_color, light, light.a);
	float shallow = smoothstep(shallow_start, shallow_end, mask.r) * shallow_color.a;
	color = vec4(mix(color.rgb, shallow_color.rgb, shallow), max(color.a, shallow));

	float foam_noise_value = texture(foam_noise, world_position * foam_noise_scale).r;
	float wave = sin(time * foam_wave_speed * foam_noise_value * foam_noise_amount
		- mask.r * foam_frequency);
	float wave_edge = 0.1 + 0.3 * ((wave + 1.0) * 0.5);
	float foam = ceil(clamp(mask.r - wave_edge, 0.0, 0.4) * foam_quantize_amount)
		/ foam_quantize_amount;
	vec4 edge = vec4(foam_color.rgb, foam * foam_color.a);
	color = mix(color, edge, edge.a);
	float depth = 1.0 - smoothstep(0.02, 0.65, mask.r);
	float opacity = mix(color.a, max(color.a, deep_water_opacity), depth);
	COLOR = vec4(color.rgb, opacity * mask.a);
}
