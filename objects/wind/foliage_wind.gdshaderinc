// Inspired by jess-hammer/tree-and-foliage-wind-shader-godot (MIT).
// Shared by the visible sprite and its projected silhouette.
uniform sampler2D wind_noise : repeat_enable, filter_linear;

// Per object type (constant, shared through ProjectedShadow's material cache).
uniform bool wind_enabled = false;
uniform vec2 wind_pivot = vec2(0.5, 1.0);
uniform float wind_base_lock = 0.35;
uniform vec2 wind_texture_size = vec2(1.0);
// true: strength, direction, speed and noise scale come from the WindController
// (global_wind_*); false: from the local values below.
uniform bool wind_follow_global = false;
uniform float wind_strength = 0.12;
uniform float wind_speed = 0.08;
uniform float wind_noise_scale = 0.003;
uniform vec2 wind_direction = vec2(1.0, 0.0);

// Set once per change by the WindController, no per-object work.
global uniform bool global_wind_enabled;
global uniform float global_wind_strength;
global uniform float global_wind_speed;
global uniform float global_wind_noise_scale;
global uniform vec2 global_wind_direction;

float foliage_wind_strength() {
	if (!wind_enabled) {
		return 0.0;
	}
	if (wind_follow_global) {
		return global_wind_enabled ? global_wind_strength : 0.0;
	}
	return wind_strength;
}

// The shader moves pixels outside the sprite; the quad grows by this many pixels.
float foliage_wind_padding() {
	float strength = foliage_wind_strength();
	return strength > 0.0 ? ceil(length(wind_texture_size) * strength) + 2.0 : 0.0;
}

vec2 foliage_wind_uv(vec2 uv, vec2 world_anchor, float time) {
	float strength = foliage_wind_strength();
	if (strength <= 0.0) {
		return uv;
	}
	vec2 direction = wind_follow_global ? global_wind_direction : wind_direction;
	float speed = wind_follow_global ? global_wind_speed : wind_speed;
	float noise_scale = wind_follow_global ? global_wind_noise_scale : wind_noise_scale;
	float height = max((wind_pivot.y - uv.y) / max(wind_pivot.y, 0.001), 0.0);
	float influence = smoothstep(wind_base_lock, 1.0, height);
	vec2 flow = direction / max(length(direction), 0.001);
	vec2 noise_uv = world_anchor * noise_scale - time * speed * flow;
	float noise_amount = texture(wind_noise, noise_uv).r;
	float gust = noise_amount - 0.5;
	float angle = strength * gust * influence * 0.2;
	vec2 pixel_delta = (uv - wind_pivot) * wind_texture_size;
	float c = cos(angle);
	float s = sin(angle);
	vec2 rotated = vec2(c * pixel_delta.x - s * pixel_delta.y,
		s * pixel_delta.x + c * pixel_delta.y);
	// Sampling against the flow bends the rendered crown toward the wind direction.
	vec2 bend = flow * strength * wind_pivot.y * wind_texture_size.y
		* (0.35 + 0.65 * noise_amount) * influence;
	return wind_pivot + (rotated - bend) / wind_texture_size;
}

bool foliage_uv_inside(vec2 uv) {
	return all(greaterThanEqual(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)));
}
