shader_type canvas_item;
render_mode unshaded;

#include "res://objects/wind/foliage_wind.gdshaderinc"

uniform vec4 shadow_color : source_color = vec4(0.06, 0.04, 0.09, 0.32);

// Projection, set per object type by ProjectedShadow (shared material copies).
uniform float object_height = 96.0;
uniform float shadow_width = 0.75;
// true: direction, length and strength follow the DayNightCycle (global_shadow_*).
uniform bool shadow_follow_global = false;
uniform vec2 shadow_direction = vec2(0.70710678, 0.70710678);
uniform float shadow_length = 96.0;

// Updated every frame by the DayNightCycle, so no node is touched per frame.
global uniform vec2 global_shadow_direction;
global uniform float global_shadow_length_factor;
global uniform float global_shadow_length_minimum;
global uniform float global_shadow_length_maximum;
global uniform float global_shadow_strength;

varying vec4 shadow_modulate;
varying float shadow_strength;
varying vec2 world_wind_anchor;

void vertex() {
	shadow_modulate = COLOR;
	vec2 local_anchor = VERTEX + (wind_pivot - UV) * wind_texture_size;
	world_wind_anchor = (MODEL_MATRIX * vec4(local_anchor, 0.0, 1.0)).xy;
	vec2 expansion = (UV * 2.0 - 1.0) * foliage_wind_padding();
	VERTEX += expansion;
	UV += expansion / wind_texture_size;

	// Skew the sprite onto the ground. VERTEX is relative to the foot pixel; its
	// x axis spreads sideways, its height (anchor -> top) becomes the length.
	vec2 direction = shadow_direction;
	float length_pixels = shadow_length;
	shadow_strength = 1.0;
	if (shadow_follow_global) {
		direction = global_shadow_direction;
		length_pixels = clamp(object_height * global_shadow_length_factor,
			global_shadow_length_minimum, global_shadow_length_maximum);
		shadow_strength = global_shadow_strength;
	}
	float anchor_height = max(wind_pivot.y * wind_texture_size.y, 1.0);
	vec2 width_axis = vec2(direction.y, -direction.x) * shadow_width;
	vec2 length_axis = -direction * length_pixels / anchor_height;
	VERTEX = width_axis * VERTEX.x + length_axis * VERTEX.y;
}

void fragment() {
	vec2 uv = foliage_wind_uv(UV, world_wind_anchor, TIME);
	#include "res://objects/wind/foliage_sampling.gdshaderinc"
	// Pixels below the ground anchor are roots, not negative object heights.
	if (uv.y >= wind_pivot.y) {
		foliage.a = 0.0;
	}
	float silhouette_alpha = foliage.a;
	COLOR = vec4(
		shadow_color.rgb * shadow_modulate.rgb,
		silhouette_alpha * shadow_color.a * shadow_modulate.a * shadow_strength
	);
}
