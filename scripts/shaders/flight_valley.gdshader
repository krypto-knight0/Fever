shader_type spatial;

// The valley floor far below the flapping course: fields, a winding river and
// drifting cloud shade, fading into the sky with distance. The pattern belongs
// to the valley itself, so it slides by with the course.
uniform vec3 mist : source_color;
uniform float haze_near = 60.0;
uniform float haze_far = 900.0;
// The floor's center in the valley's own space, as x and z.
uniform vec2 offset = vec2(0.0);
uniform float shade_drift = 0.0;
uniform bool cloud_shade_on = true;
// Endless Practice slides the valley without end. Then the floor repeats every
// `period`, in the valley's own space, blending over the last stretch of each one so
// no seam shows. Zero leaves it as it is.
uniform vec2 period = vec2(0.0);
varying vec2 land;
varying vec3 world;

void vertex() {
	land = VERTEX.xz + offset;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// How far a point is from the river's middle, which winds across the valley.
float river_gap(vec2 p) {
	float line_z = -430.0 + 38.0 * sin(p.x * 0.012 + 0.7) + 16.0 * sin(p.x * 0.031 - 1.1);
	return abs(p.y - line_z);
}

vec3 floor_color(vec2 p) {
	// Broad fields in a few greens, with lighter meadows between.
	float wide = 0.5 + 0.3 * sin(p.x * 0.021 + 1.9 * sin(p.y * 0.013)) + 0.2 * sin(p.y * 0.034 - p.x * 0.011);
	float patch = 0.5 + 0.5 * sin(p.x * 0.083 + 2.3 * sin(p.y * 0.051)) * sin(p.y * 0.069 + p.x * 0.027);
	vec3 deep = vec3(0.26, 0.48, 0.2);
	vec3 meadow = vec3(0.5, 0.68, 0.26);
	vec3 color = mix(deep, meadow, smoothstep(0.25, 0.85, wide));
	color *= 0.9 + 0.2 * patch;
	// Woods darken the ground where the forests stand.
	float wood = smoothstep(0.55, 0.75, 0.5 + 0.5 * sin(p.x * 0.017 - 0.4) * sin(p.y * 0.021 + 1.2));
	color = mix(color, vec3(0.17, 0.36, 0.2), wood * 0.55);

	// The river, with pale banks.
	float gap = river_gap(p);
	float width = 5.5 + 1.5 * sin(p.x * 0.05);
	float bank = 1.0 - smoothstep(width, width + 3.0, gap);
	color = mix(color, vec3(0.78, 0.74, 0.52), bank);
	float water = 1.0 - smoothstep(width - 1.5, width, gap);
	vec3 river = mix(vec3(0.2, 0.52, 0.78), vec3(0.42, 0.72, 0.9), 0.5 + 0.5 * sin(p.x * 0.2 + p.y * 0.4));
	color = mix(color, river, water);

	// Cloud shade drifting over the valley.
	if (cloud_shade_on) {
		vec2 q = p + vec2(shade_drift, 0.0);
		float cloud = smoothstep(0.62, 0.86, 0.5 + 0.5 * sin(q.x * 0.019 + 1.3 * sin(q.y * 0.017)) * sin(q.y * 0.023 - 0.6));
		color *= 1.0 - 0.22 * cloud;
	}
	return color;
}

void fragment() {
	vec2 p = land;
	float away = distance(world, CAMERA_POSITION_WORLD);
	vec3 color;
	if (period == vec2(0.0)) {
		color = floor_color(p);
	} else {
		float u = dot(p, period) / dot(period, period);
		vec2 q = p - floor(u) * period;
		float blend = smoothstep(0.7, 1.0, fract(u));
		color = mix(floor_color(q), floor_color(q - period), blend);
	}
	float haze = smoothstep(haze_near, haze_far, away);
	ALBEDO = color * (1.0 - haze);
	EMISSION = mist * haze;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
