shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/shaders/map_daylight.gdshaderinc"

// The cavalry road: a packed dirt road of three lanes over a grassy hill, with
// fields beyond, all sliding toward the rider. Cloud shade rides along with the
// land, and distance fades everything into the sky.
uniform vec3 mist : source_color;
// How far the land has travelled toward the rider, in world units.
uniform float scroll = 0.0;
uniform float lane = 2.0;
uniform float road_half = 3.4;
uniform float haze_near = 40.0;
uniform float haze_far = 600.0;
// The shade's middle, in the road's own coordinates: across, and along the land.
uniform vec2 shade_center = vec2(0.0, 30.0);
uniform bool cloud_shade_on = true;
varying vec2 land;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Across the road, and along it, fixed to the land as it slides.
	land = vec2(VERTEX.x, -VERTEX.z + scroll);
}

void fragment() {
	vec2 p = land;
	float away = distance(world, CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(20.0, 70.0, away);
	float across = abs(p.x);

	// Meadow and fields, finer close by.
	float wide = 0.5 + 0.28 * sin(p.x * 0.041 + 1.7 * sin(p.y * 0.023)) + 0.22 * sin(p.y * 0.067 - p.x * 0.019);
	float fine = 0.5 + 0.5 * sin(p.x * 0.73 + 2.0 * sin(p.y * 0.41)) * sin(p.y * 0.57 + p.x * 0.29);
	vec3 grass = mix(vec3(0.42, 0.62, 0.22), field_turf(p * 0.7), near);
	vec3 color = grass * mix(vec3(0.66, 0.74, 0.62), vec3(0.92, 0.92, 0.76), wide);
	color *= 1.0 + (fine - 0.5) * 0.14 * near;
	// Mown strips along the verges.
	float strip = smoothstep(0.35, 0.65, abs(fract(p.y / 4.0) * 2.0 - 1.0));
	color *= 1.0 + (strip - 0.5) * 0.08 * (1.0 - smoothstep(road_half + 6.0, road_half + 14.0, across));

	// The road: packed dirt, darker in the hoof-worn middle of each lane, with
	// pale dashes between lanes and a soft verge.
	float edge = road_half + 0.12 * sin(p.y * 0.9) + 0.06 * sin(p.y * 2.3);
	float road = 1.0 - smoothstep(edge - 0.18, edge + 0.1, across);
	vec3 dirt = vec3(0.82, 0.58, 0.40) * (0.92 + 0.1 * fine);
	float worn = 1.0 - smoothstep(0.0, lane * 0.32, abs(fract(p.x / lane + 0.5) - 0.5) * lane);
	dirt = mix(dirt, vec3(0.70, 0.47, 0.32), worn * 0.32);
	float divider = 1.0 - smoothstep(0.05, 0.11, abs(across - lane * 0.5));
	float dash = step(0.45, fract(p.y / 3.0));
	dirt = mix(dirt, vec3(0.98, 0.86, 0.66), divider * dash * 0.7);
	// A pale lip where the dirt meets the grass.
	float lip = (1.0 - smoothstep(0.0, 0.35, abs(across - edge))) * 0.35;
	color = mix(color, vec3(0.92, 0.8, 0.6), lip);
	color = mix(color, dirt, road);

	// Cloud shade drifting along with the land.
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
