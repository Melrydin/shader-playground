shader_type canvas_item;
render_mode unshaded;

#include "res://objects/wind/foliage_wind.gdshaderinc"

uniform vec4 shadow_color : source_color = vec4(0.06, 0.04, 0.09, 0.32);

varying vec4 shadow_modulate;
varying vec2 world_wind_anchor;

void vertex() {
	shadow_modulate = COLOR;
	vec2 local_anchor = VERTEX + (wind_pivot - UV) * wind_texture_size;
	world_wind_anchor = (MODEL_MATRIX * vec4(local_anchor, 0.0, 1.0)).xy;
	vec2 expansion = (UV * 2.0 - 1.0) * wind_padding;
	VERTEX += expansion;
	UV += expansion / wind_texture_size;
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
		silhouette_alpha * shadow_color.a * shadow_modulate.a
	);
}
