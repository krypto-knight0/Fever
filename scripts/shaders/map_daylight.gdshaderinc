uniform bool field_lighting = false;
uniform vec2 cloud_center;
varying vec2 field_position;

vec3 field_light(vec3 color) {
	if (!field_lighting) { return color; }
	vec2 p = field_position;
	// A long, feathered shadow reaches onto the board from its western edge.
	float edge = 0.8 + 0.47 * sin(p.y * 0.67) + 0.24 * sin(p.y * 1.39 + 1.2);
	float shade = 0.21 * (1.0 - smoothstep(edge - 1.0, edge + 1.35, p.x));
	// Three overlapping lobes share a penumbra and drift across tile seams.
	vec2 delta = p - cloud_center;
	float a = length(delta / vec2(2.3, 1.9));
	float b = length((delta - vec2(1.65, 0.55)) / vec2(2.0, 1.48));
	float c = length((delta + vec2(1.66, 0.4)) / vec2(1.85, 1.25));
	float cloud = 1.0 - smoothstep(0.55, 1.38, min(a, min(b, c)));
	return color * (vec3(1.0) - (shade + 0.20 * cloud) * vec3(1.0, 0.84, 0.59));
}
