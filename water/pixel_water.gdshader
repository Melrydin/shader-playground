shader_type canvas_item;
render_mode blend_mix;

#include "res://water/shore_field.gdshaderinc"

// Port of jess-hammer's MIT VisualShader. See THIRD_PARTY_NOTICES.txt in the project root.
// Reference effects with an optional depth opacity; GLES-compatible a*b+c.
uniform vec4 water_color : source_color = vec4(0.552941, 0.549020, 0.552941, 0.796078);
uniform float deep_water_opacity : hint_range(0.0, 1.0) = 0.0;
// Clears deep water towards the middle, so fish below the surface show through.
uniform float see_through : hint_range(0.0, 1.0) = 0.4;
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
// Shore seen from land to water: a sandy rim at the waterline, then a pale line
// where the water starts. The waves wash over the rim; widths are in pixels.
// The rim width depends on the ground next to it; 0 means no rim.
// Alpha of rim_color lets the ground show through, which keeps the rim subtle.
uniform vec4 rim_color : source_color = vec4(0.62, 0.46, 0.27, 0.6);
uniform float rim_width_dirt : hint_range(0.0, 8.0) = 0.0;
uniform float rim_width_sand : hint_range(0.0, 8.0) = 0.0;
uniform float rim_width_grass : hint_range(0.0, 8.0) = 3.0;
// Large variation lets the rim thin out and break into patches along the coast.
uniform float rim_width_variation : hint_range(0.0, 4.0) = 2.5;
// The land side of the rim is dry and a little lighter.
uniform float rim_dry_width : hint_range(0.0, 4.0) = 1.0;
uniform float rim_dry_brightness : hint_range(1.0, 1.5) = 1.1;
uniform vec4 edge_line_color : source_color = vec4(0.54, 0.53, 0.45, 0.5);
uniform float edge_line_width : hint_range(0.0, 6.0) = 2.0;
// Pixel noise on every boundary (in pixels), so bands interlock like pixel art.
uniform float edge_dither : hint_range(0.0, 3.0) = 1.5;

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
	bool preview = TEXTURE_PIXEL_SIZE == vec2(1.0);
	float coast = preview ? shore_preview_level(UV) : shore_level(world_position);
	if (coast < SHORE_LINE) {
		discard;
	}
	int ground = preview ? 2 : shore_ground(world_position);
	float rim_width = ground == 1 ? rim_width_sand : (ground == 2 ? rim_width_grass : rim_width_dirt);
	float rim_noise = shore_wobble(pixel * 1.9 + vec2(31.0, 5.0)) * rim_width_variation;
	float rim = rim_width > 0.0 ? max(0.0, rim_width + rim_noise) : 0.0;
	float dither = (shore_hash(pixel) - 0.5) * edge_dither;
	// Distance from the moving water edge, which lies just beyond the sandy rim.
	float level = coast - rim + shore_wave;
	bool on_rim = level + dither < 0.0;
	if (on_rim && rim_width <= 0.0) {
		discard; // Receding wave on a shore without rim: show the wet ground.
	}
	level = max(level, 0.0);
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
	float line = (1.0 - step(edge_line_width, level - dither)) * edge_line_color.a;
	color = vec4(mix(color.rgb, edge_line_color.rgb, line), max(color.a, line));
	float depth = 1.0 - smoothstep(0.02, 0.65, mask.r);
	float opacity = mix(color.a, max(color.a, deep_water_opacity), depth);
	// Surface light stays: only the water body gets clearer.
	opacity *= 1.0 - see_through * depth * (1.0 - light.a);
	vec4 rim_shade = rim_color;
	rim_shade.rgb *= coast + dither < rim_dry_width ? rim_dry_brightness : 1.0;
	COLOR = on_rim ? rim_shade * sprite_modulate : vec4(color.rgb, opacity * mask.a);
}
