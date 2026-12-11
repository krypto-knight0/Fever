// The minigames' ground: painted turf that stands in for the grass where the blades
// thin out and sink away, and the noise that roughs up their dirt roads and paths.
// The scene sets turf_near and turf_far to where its blades start thinning and where
// the last have gone, from the eye.
uniform float turf_near = 10.0;
uniform float turf_far = 30.0;

float turf_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float turf_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = turf_hash(i);
	float b = turf_hash(i + vec2(1.0, 0.0));
	float c = turf_hash(i + vec2(0.0, 1.0));
	float d = turf_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// How much of a pattern this fine survives at this pixel: it fades out before it
// would shimmer.
float turf_detail(vec2 p, float size) {
	vec2 w = fwidth(p) / size;
	return 1.0 - smoothstep(0.3, 0.9, max(w.x, w.y));
}

// Grass seen from above and afar: lighter, yellower clumps where the blade tips
// catch the sun. Near the eye the blades cover it, so it only has to match them as
// they thin.
vec3 painted_turf(vec3 color, vec2 p, float away) {
	float lift = mix(0.4, 1.0, smoothstep(turf_near, turf_far, away));
	float clump = turf_noise(p * vec2(1.7, 1.3)) * 0.55 + turf_noise(p * vec2(4.6, 3.4) + 7.0) * 0.45;
	float detail = turf_detail(p, 0.4);
	vec3 tips = color * vec3(1.3, 1.21, 1.62);
	return mix(color, tips, lift * mix(0.8, 0.45 + 0.7 * clump, detail));
}

// Loose stones over dirt, one or none to a cell of `size`: 1 on a stone, with its
// sunlit side above 1, and 0 between.
float turf_pebbles(vec2 p, float size, float share) {
	vec2 cell = floor(p / size);
	vec2 f = fract(p / size);
	float h = turf_hash(cell + 3.1);
	if (h > share) { return 0.0; }
	vec2 middle = vec2(0.3) + 0.4 * vec2(turf_hash(cell + 11.7), turf_hash(cell + 23.9));
	float radius = 0.08 + 0.1 * turf_hash(cell + 41.3);
	vec2 off = (f - middle) / radius;
	float r = length(off * vec2(1.0, 1.3));
	return (1.0 - smoothstep(0.75, 1.0, r)) * (1.0 + 0.35 * clamp(-off.y, 0.0, 1.0)) * turf_detail(p, size * 0.5);
}
