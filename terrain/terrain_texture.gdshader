shader_type canvas_item;

uniform sampler2D terrain_texture
	: source_color, repeat_enable, filter_nearest;

uniform float texture_scale : hint_range(0.25, 8.0, 0.25) = 1.0;

varying vec2 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 base_color = COLOR;

	// Detect opaque red pixels in the original tile.
	float mask = step(0.9, base_color.r)
		* (1.0 - step(0.1, base_color.g))
		* (1.0 - step(0.1, base_color.b))
		* step(0.5, base_color.a);

	// Map the repeating texture across the whole terrain.
	vec2 texture_size = vec2(textureSize(terrain_texture, 0));
	vec2 terrain_uv = world_position / (texture_size * texture_scale);
	vec4 terrain_color = texture(terrain_texture, terrain_uv);

	// Replace red areas and preserve the original transparency.
	COLOR = vec4(
		mix(base_color.rgb, terrain_color.rgb, mask),
		base_color.a
	);
}
