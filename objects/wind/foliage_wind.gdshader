shader_type canvas_item;

#include "res://objects/wind/foliage_wind.gdshaderinc"

varying vec2 world_wind_anchor;
varying vec4 sprite_modulate;

void vertex() {
	sprite_modulate = COLOR;
	vec2 local_anchor = VERTEX + (wind_pivot - UV) * wind_texture_size;
	world_wind_anchor = (MODEL_MATRIX * vec4(local_anchor, 0.0, 1.0)).xy;
	vec2 expansion = (UV * 2.0 - 1.0) * foliage_wind_padding();
	VERTEX += expansion;
	UV += expansion / wind_texture_size;
}

void fragment() {
	vec2 uv = foliage_wind_uv(UV, world_wind_anchor, TIME);
	#include "res://objects/wind/foliage_sampling.gdshaderinc"
	COLOR = foliage * sprite_modulate;
}
