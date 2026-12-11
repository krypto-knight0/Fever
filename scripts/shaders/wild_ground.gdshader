shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/shaders/map_daylight.gdshaderinc"
#include "res://scripts/shaders/stage_turf.gdshaderinc"

// The wood's floor: turf crossed by dirt trails that fork and rejoin, sliding
// toward the rider. The trails are the rules' own curves (wild_ride.gd), so what's
// drawn as trail always rides as trail.
const int LEGS = 12;
const int MOST_TRAILS = 5;
uniform vec3 mist : source_color;
// Each leg's trails: across at its start and end, and half the width. No width is
// no trail.
uniform vec4 trails[60];
uniform float leg_length = 24.0;
uniform float join_width = 1.95;
// How far the land has travelled toward the rider, in world units.
uniform float scroll = 0.0;
// How far an endless ride has moved the wood back, so the turf's pattern and the
// cloud shade carry on unbroken across it. The trails are drawn from where they are now.
uniform float origin = 0.0;
uniform float haze_near = 40.0;
uniform float haze_far = 600.0;
uniform vec2 shade_center = vec2(0.0, 30.0);
uniform bool cloud_shade_on = true;
varying vec2 land;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	land = vec2(VERTEX.x, -VERTEX.z + scroll);
}

void fragment() {
	vec2 p = land + vec2(0.0, origin);
	float away = distance(world, CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(26.0, 85.0, away);

	float wide = 0.5 + 0.28 * sin(p.x * 0.041 + 1.7 * sin(p.y * 0.023)) + 0.22 * sin(p.y * 0.067 - p.x * 0.019);
	float fine = 0.5 + 0.5 * sin(p.x * 0.73 + 2.0 * sin(p.y * 0.41)) * sin(p.y * 0.57 + p.x * 0.29);
	vec3 grass = mix(vec3(0.42, 0.62, 0.22), field_turf(p * 0.7), near);
	vec3 color = grass * mix(vec3(0.66, 0.74, 0.62), vec3(0.92, 0.92, 0.76), wide);
	color *= 1.0 + (fine - 0.5) * 0.16 * near;
	color = painted_turf(color, p, away);

	// How far outside the nearest trail's edge, and how far from its middle.
	float along = land.y / leg_length;
	int leg = clamp(int(floor(along)), 0, LEGS - 1);
	float u = clamp(along - float(leg), 0.0, 1.0);
	float ease = u * u * (3.0 - 2.0 * u);
	float outside = 1000.0;
	float middle = 1000.0;
	for (int i = 0; i < MOST_TRAILS; i++) {
		vec4 trail = trails[leg * MOST_TRAILS + i];
		if (trail.z <= 0.0) { continue; }
		float slope = (trail.y - trail.x) * 6.0 * u * (1.0 - u) / leg_length;
		float off = abs(p.x - mix(trail.x, trail.y, ease)) / sqrt(1.0 + slope * slope);
		outside = min(outside, off - mix(join_width, trail.z, 4.0 * u * (1.0 - u)));
		middle = min(middle, off);
	}
	// Rough edges, smoothed out where they'd shimmer far off.
	outside += (0.13 * sin(p.y * 0.9 + p.x) + 0.07 * sin(p.y * 2.3 - p.x * 1.7)) * near;
	outside += (turf_noise(p * vec2(1.6, 2.3)) - 0.5) * 0.35 * turf_detail(p, 0.5);
	float soft = 0.12 + away * 0.004;
	float grit = turf_noise(p * 2.3) * 0.6 + turf_noise(p * 7.1 + 3.0) * 0.4;
	vec3 dirt = vec3(0.82, 0.58, 0.40) * (0.9 + 0.1 * fine + 0.16 * (grit - 0.5) * turf_detail(p, 0.2));
	dirt *= 1.0 - 0.1 * smoothstep(0.55, 0.8, turf_noise(p * vec2(0.35, 0.22) + 9.0));
	// Worn darker down the middle, with two ruts.
	dirt = mix(dirt, vec3(0.70, 0.47, 0.32), (1.0 - smoothstep(0.2, 1.3, middle)) * 0.34);
	float rut = 1.0 - smoothstep(0.05, 0.2, abs(middle - 0.62));
	dirt = mix(dirt, vec3(0.62, 0.41, 0.28), rut * 0.3 * near);
	// A strip of weeds down the middle, between the ruts.
	float weed = step(0.6, turf_noise(p * vec2(4.0, 2.6) + 4.0)) * (1.0 - smoothstep(0.12, 0.3, middle)) * turf_detail(p, 0.25);
	dirt = mix(dirt, vec3(0.52, 0.62, 0.27), weed * 0.7);
	float stone = turf_pebbles(p + vec2(0.0, 0.37), 0.36, 0.2);
	dirt = mix(dirt, dirt * vec3(0.9, 0.93, 0.98) * (0.8 + 0.25 * stone), min(stone, 1.0) * 0.8);
	float lip = (1.0 - smoothstep(0.0, 0.4, abs(outside))) * 0.35;
	color = mix(color, vec3(0.92, 0.8, 0.6), lip);
	color = mix(color, dirt, 1.0 - smoothstep(-soft, soft, outside));

	if (cloud_shade_on) {
		vec2 delta = p - shade_center;
		float a = length(delta / vec2(9.0, 7.0));
		float b = length((delta - vec2(6.5, 3.0)) / vec2(7.0, 5.5));
		float c = length((delta + vec2(7.0, 2.0)) / vec2(6.5, 5.0));
		float cloud = 1.0 - smoothstep(0.55, 1.35, min(a, min(b, c)));
		color *= vec3(1.0) - 0.2 * cloud * vec3(1.0, 0.86, 0.62);
	}

	float haze = smoothstep(haze_near, haze_far, away) * 0.86;
	ALBEDO = color * (1.0 - haze);
	EMISSION = mist * haze;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
