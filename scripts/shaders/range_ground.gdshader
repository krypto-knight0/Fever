shader_type spatial;
#include "res://scripts/shaders/map_daylight.gdshaderinc"
#include "res://scripts/shaders/stage_turf.gdshaderinc"
#include "res://scripts/shaders/range_path.gdshaderinc"

// The archery range: mown turf down a lane, a worn path out to the enemy's
// clearing, cloud shade drifting across, and distance fading into the sky.
uniform vec3 mist : source_color;
uniform vec2 shade_center = vec2(0.0, -20.0);
uniform bool cloud_shade_on = true;
uniform float haze_near = 40.0;
uniform float haze_far = 330.0;
varying vec2 land;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	land = world.xz - origin;
}

void fragment() {
	vec2 p = land;
	float away = distance(world, CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(18.0, 70.0, away);
	float wide = 0.5 + 0.28 * sin(p.x * 0.041 + 1.7 * sin(p.y * 0.023)) + 0.22 * sin(p.y * 0.067 - p.x * 0.019);
	float fine = 0.5 + 0.5 * sin(p.x * 0.73 + 2.0 * sin(p.y * 0.41)) * sin(p.y * 0.57 + p.x * 0.29);
	vec3 base = mix(vec3(0.42, 0.62, 0.22), field_turf(p * 0.7), near);
	vec3 color = base * mix(vec3(0.66, 0.74, 0.62), vec3(0.92, 0.92, 0.76), wide);
	color *= 1.0 + (fine - 0.5) * 0.14 * near;
	color = painted_turf(color, p, away);

	// The mown lane: broad stripes across the range, fading out at the sides.
	float lane = 1.0 - smoothstep(7.0, 11.0, abs(p.x - path_x(p.y)));
	float stripe = smoothstep(0.35, 0.65, abs(fract(p.y / 3.2) * 2.0 - 1.0));
	color *= 1.0 + (stripe - 0.5) * 0.1 * lane * (1.0 - smoothstep(40.0, 120.0, away));

	// A worn path from the archer to the clearing, lighter where most feet go.
	float before = path_stretch(p);
	float ragged = path_ragged(p, turf_detail(p, 0.5));
	float off_path = abs(p.x - path_x(p.y));
	float half_width = path_half_width(p, ragged);
	float trail = (1.0 - smoothstep(half_width - 0.22, half_width + 0.12, off_path)) * before;
	float grit = turf_noise(p * 2.7) * 0.6 + turf_noise(p * 8.3 + 5.0) * 0.4;
	vec3 dirt = vec3(0.80, 0.66, 0.46) * (0.88 + 0.1 * fine + 0.14 * (grit - 0.5) * turf_detail(p, 0.2));
	// Trodden paler down the middle, darker and damp toward the edges.
	dirt = mix(dirt, vec3(0.66, 0.53, 0.36), smoothstep(0.2, 0.9, off_path / half_width) * 0.6);
	// Two faint footworn lines.
	dirt *= 1.0 - 0.07 * (1.0 - smoothstep(0.04, 0.16, abs(off_path - 0.3))) * turf_detail(p, 0.15);
	float stone = turf_pebbles(p + vec2(0.0, 0.37), 0.34, 0.2);
	dirt = mix(dirt, dirt * vec3(0.9, 0.93, 0.98) * (0.8 + 0.25 * stone), min(stone, 1.0) * 0.8);
	float edge = clearing_edge(p, ragged);
	// Tufts holding on along the path's edge, but not in the trampled clearing.
	float tuft = smoothstep(0.68, 0.76, turf_noise(p * 7.0 + 2.0)) * smoothstep(0.72, 0.98, off_path / half_width) * turf_detail(p, 0.15);
	float sand = max(trail * (1.0 - tuft * 0.7), 1.0 - smoothstep(clearing - 0.3, clearing + 0.15, edge));
	color = mix(color, dirt, sand);
	// A soft darker rim settles the clearing into the grass.
	color *= 1.0 - 0.18 * smoothstep(clearing - 0.4, clearing, edge) * (1.0 - smoothstep(clearing + 0.1, clearing + 1.2, edge));

	// Slow cloud shadows, three lobes sharing one soft edge.
	if (cloud_shade_on) {
		vec2 delta = p - shade_center;
		float a = length(delta / vec2(9.0, 7.0));
		float b = length((delta - vec2(6.5, 3.0)) / vec2(7.0, 5.5));
		float c = length((delta + vec2(7.0, 2.0)) / vec2(6.5, 5.0));
		float cloud = 1.0 - smoothstep(0.55, 1.35, min(a, min(b, c)));
		color *= vec3(1.0) - 0.2 * cloud * vec3(1.0, 0.86, 0.62);
	}

	float haze = smoothstep(haze_near, haze_far, away) * 0.82;
	ALBEDO = color * (1.0 - haze);
	EMISSION = mist * haze;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
