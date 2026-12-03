// One pixel-wide ring line on the water, shared by splash rings (WaterRipples)
// and raindrop rings (Rain). Needs shore_field.gdshaderinc for its noise.

uniform vec4 ring_color : source_color = vec4(0.86, 0.94, 0.96, 0.75);
// Rings are ellipses: the top-down view squashes their height.
uniform float ring_squash : hint_range(0.3, 1.0) = 0.6;
// Pixels from the coast where rings stop.
uniform float shore_inset : hint_range(0.0, 8.0) = 1.0;
// Pixels the ring line bulges in and out, so no two rings are perfect ellipses.
uniform float ring_wobble : hint_range(0.0, 2.0) = 0.7;
// Share of the ring line that breaks up as it spreads.
uniform float ring_gaps : hint_range(0.0, 0.9) = 0.35;

// Opacity of one ring line at `pixel`, broken and bent by the ring's seed.
float ring_line(vec2 pixel, vec2 centre, float radius, float age, float seed) {
	vec2 delta = (pixel - floor(centre + 0.5)) * vec2(1.0, 1.0 / ring_squash);
	float distance_from_centre = length(delta);
	vec2 around = distance_from_centre > 0.0 ? delta / distance_from_centre : vec2(1.0, 0.0);
	float wobble = (shore_value_noise(around * 1.7 + seed) - 0.5) * 2.0 * ring_wobble;
	float on_line = step(abs(distance_from_centre - radius - wobble * min(radius * 0.5, 1.0)), 0.55);
	// Gaps open up as the ring grows older and thinner.
	float gap_noise = shore_value_noise(around * 3.1 + vec2(seed * 1.3, age * 1.5));
	float kept = step(ring_gaps * age, gap_noise);
	// Three opacity levels instead of a smooth fade keep the ring pixel-art crisp.
	return on_line * kept * ceil((1.0 - age) * 3.0) / 3.0;
}
