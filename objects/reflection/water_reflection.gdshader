shader_type canvas_item;

#include "res://objects/wind/foliage_wind.gdshaderinc"
#include "res://water/shore_field.gdshaderinc"

// Set per object type by WaterReflection (shared material copies).
uniform float reflection_length = 110.0;

group_uniforms look;
uniform vec4 reflection_tint : source_color = vec4(0.2, 0.34, 0.42, 1.0);
uniform float tint_amount : hint_range(0.0, 1.0) = 0.2;
uniform float brightness : hint_range(0.0, 1.5) = 1.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.8;
// Pixels from the coast where the mirror image starts.
uniform float shore_inset : hint_range(0.0, 8.0) = 2.0;
// Opacity levels of the fade; few levels keep it reading as pixel art.
uniform float fade_steps : hint_range(1.0, 16.0, 1.0) = 4.0;
group_uniforms;

group_uniforms waves;
// Waves shift whole rows by whole pixels, so the image moves without blurring.
uniform float wave_shift : hint_range(0.0, 3.0, 1.0) = 1.0;
// Extra shift at the far end of the reflection, where the image breaks up more.
uniform float wave_shift_far : hint_range(0.0, 3.0, 1.0) = 1.0;
uniform float wave_rows : hint_range(1.0, 8.0, 1.0) = 2.0;
uniform float wave_length : hint_range(2.0, 64.0) = 14.0;
uniform float wave_speed : hint_range(0.0, 8.0) = 1.8;
// Extra shift at full rain (global_rain_intensity, set by Rain).
uniform float rain_wave_shift : hint_range(0.0, 3.0, 1.0) = 1.0;
group_uniforms;

global uniform float global_rain_intensity;

varying vec4 reflection_modulate;
varying vec2 world_wind_anchor;
varying vec2 world_position;
varying float foot_distance;

void vertex() {
	reflection_modulate = COLOR;
	vec2 local_anchor = VERTEX + (wind_pivot - UV) * wind_texture_size;
	world_wind_anchor = (MODEL_MATRIX * vec4(local_anchor, 0.0, 1.0)).xy;
	vec2 expansion = (UV * 2.0 - 1.0) * foliage_wind_padding();
	VERTEX += expansion;
	UV += expansion / wind_texture_size;
	// The node sits on the foot pixel, so flipping y mirrors the image at the foot.
	VERTEX.y = -VERTEX.y;
	foot_distance = VERTEX.y;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float reflection_row_shift(vec2 pixel, float distance_ratio) {
	float band = floor(pixel.y / wave_rows);
	float phase = band * wave_rows * TAU / wave_length + TIME * wave_speed
		+ shore_value_noise(vec2(pixel.x * 0.02, band * 0.37)) * TAU;
	float amplitude = wave_shift + wave_shift_far * distance_ratio
		+ rain_wave_shift * global_rain_intensity;
	return round(sin(phase) * amplitude);
}

void fragment() {
	vec2 pixel = floor(world_position);
	if (shore_level(world_position) < shore_inset) {
		discard;
	}
	float distance_ratio = clamp(foot_distance / reflection_length, 0.0, 1.0);
	float shift = reflection_row_shift(pixel, distance_ratio);
	vec2 shifted_uv = UV + vec2(shift / wind_texture_size.x, 0.0);
	vec2 uv = foliage_wind_uv(shifted_uv, world_wind_anchor, TIME);
	#include "res://objects/wind/foliage_sampling.gdshaderinc"
	// Pixels below the ground anchor are roots, which stay under the ground.
	if (uv.y >= wind_pivot.y) {
		foliage.a = 0.0;
	}
	// Dithered steps: neighbouring pixels change level at slightly different rows.
	float level = (1.0 - distance_ratio) * fade_steps + shore_hash(pixel + vec2(7.0, 3.0)) - 1.0;
	float fade = clamp(ceil(level), 0.0, fade_steps) / fade_steps;
	vec3 color = mix(foliage.rgb * brightness, reflection_tint.rgb, tint_amount);
	COLOR = vec4(color * reflection_modulate.rgb,
		foliage.a * opacity * fade * reflection_modulate.a);
}
