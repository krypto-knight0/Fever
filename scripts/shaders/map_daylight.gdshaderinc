uniform bool field_lighting = false;
uniform vec2 cloud_center;
uniform bool cloud_shade = true;
varying vec2 field_position;

vec3 field_light_at(vec3 color, vec2 p) {
	if (!field_lighting || !cloud_shade) { return color; }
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

vec3 field_light(vec3 color) {
	return field_light_at(color, field_position);
}

// The map's soft green patches, for ground that lies under the blades.
vec3 field_turf(vec2 p) {
	float patch = 0.5 + 0.25 * sin(p.x * 2.3 + p.y) + 0.25 * cos(p.y * 2.1 - p.x);
	return mix(vec3(0.40, 0.60, 0.20), vec3(0.47, 0.67, 0.24), patch);
}
