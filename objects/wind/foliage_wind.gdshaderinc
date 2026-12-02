// Inspired by jess-hammer/tree-and-foliage-wind-shader-godot (MIT).
// Shared by the visible sprite and its projected silhouette.
uniform sampler2D wind_noise : repeat_enable, filter_linear;

instance uniform bool wind_enabled : instance_index(0) = false;
instance uniform float wind_strength : instance_index(1) = 0.12;
instance uniform float wind_speed : instance_index(2) = 0.08;
instance uniform float wind_noise_scale : instance_index(3) = 0.003;
instance uniform vec2 wind_pivot : instance_index(4) = vec2(0.5, 1.0);
instance uniform float wind_base_lock : instance_index(5) = 0.35;
instance uniform vec2 wind_texture_size : instance_index(6) = vec2(1.0);
instance uniform float wind_padding : instance_index(7) = 0.0;
instance uniform vec2 wind_direction : instance_index(8) = vec2(1.0, 0.0);

vec2 foliage_wind_uv(vec2 uv, vec2 world_anchor, float time) {
	if (!wind_enabled || wind_strength <= 0.0) {
		return uv;
	}
	float height = max((wind_pivot.y - uv.y) / max(wind_pivot.y, 0.001), 0.0);
	float influence = smoothstep(wind_base_lock, 1.0, height);
	vec2 flow = wind_direction / max(length(wind_direction), 0.001);
	vec2 noise_uv = world_anchor * wind_noise_scale - time * wind_speed * flow;
	float noise_amount = texture(wind_noise, noise_uv).r;
	float gust = noise_amount - 0.5;
	float angle = wind_strength * gust * influence * 0.2;
	vec2 pixel_delta = (uv - wind_pivot) * wind_texture_size;
	float c = cos(angle);
	float s = sin(angle);
	vec2 rotated = vec2(c * pixel_delta.x - s * pixel_delta.y,
		s * pixel_delta.x + c * pixel_delta.y);
	// Sampling against the flow bends the rendered crown toward the wind direction.
	vec2 bend = flow * wind_strength * wind_pivot.y * wind_texture_size.y
		* (0.35 + 0.65 * noise_amount) * influence;
	return wind_pivot + (rotated - bend) / wind_texture_size;
}

bool foliage_uv_inside(vec2 uv) {
	return all(greaterThanEqual(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)));
}
