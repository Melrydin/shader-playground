// Fragment-body include: UV is the original coordinate, uv the wind-warped one.
// Built-in TEXTURE must be sampled here rather than passed through sampler arguments.
vec4 foliage = vec4(0.0);
if (foliage_uv_inside(uv)) {
	// Fetch one texel without interpolation, including during subpixel wind movement.
	ivec2 pixel = ivec2(floor(uv * vec2(textureSize(TEXTURE, 0))));
	foliage = texelFetch(TEXTURE, pixel, 0);
}
