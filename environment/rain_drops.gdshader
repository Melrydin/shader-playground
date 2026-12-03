shader_type canvas_item;

#include "res://environment/rain_drop.gdshaderinc"

// The MultiMesh mesh is a unit quad; each instance becomes one cell of the
// raindrop atlas (TEXTURE). Must match RaindropAtlas.
const vec2 ATLAS_CELL = vec2(5.0, 19.0);
const vec2 ATLAS_ANCHOR = vec2(2.0, 18.0);
const float ATLAS_MAXIMUM_TRAIL = 16.0;

varying flat vec2 atlas_corner;
varying flat float drop_alpha;
varying vec2 cell_pixel;

void vertex() {
	RainDrop drop = rain_drop(INSTANCE_ID, TIME);
	bool falling = drop.since_start >= 0.0 && drop.since_start < drop.fall_seconds;
	vec2 bottom = drop.landing - drop.direction * (drop.fall_distance - drop.speed * drop.since_start);
	float width = clamp(round(mix(drop_width.x, drop_width.y, drop.size)), 1.0, 5.0);
	float trail = clamp(round(mix(drop_length.x, drop_length.y, drop.size)), 0.0, ATLAS_MAXIMUM_TRAIL);
	atlas_corner = vec2(trail, width - 1.0) * ATLAS_CELL;
	drop_alpha = mix(0.55, 1.0, drop.size);
	cell_pixel = VERTEX * ATLAS_CELL;
	// Drops that are not falling collapse to nothing and cost no fragments.
	VERTEX = falling ? round(bottom) - ATLAS_ANCHOR + VERTEX * ATLAS_CELL : vec2(-1.0e6);
}

void fragment() {
	ivec2 texel = ivec2(atlas_corner + clamp(floor(cell_pixel), vec2(0.0), ATLAS_CELL - 1.0));
	vec4 colour = texelFetch(TEXTURE, texel, 0);
	COLOR = vec4(colour.rgb, colour.a * drop_alpha);
}
