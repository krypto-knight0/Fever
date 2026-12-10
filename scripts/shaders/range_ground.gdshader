shader_type spatial;
#include "res://scripts/shaders/map_daylight.gdshaderinc"

// The archery range: mown turf down a lane, a worn path out to the enemy's
// clearing, cloud shade drifting across, and distance fading into the sky.
uniform vec3 mist : source_color;
// Where the path ends, as stage x and z, and how wide its clearing is.
uniform vec2 target = vec2(0.0, -30.0);
uniform float clearing = 2.4;
// Where the worn path starts, nearest the viewer.
uniform float path_end = 1.5;
uniform vec2 shade_center = vec2(0.0, -20.0);
uniform bool cloud_shade_on = true;
uniform float haze_near = 40.0;
uniform float haze_far = 330.0;
// The stage's own origin, so the pattern uses the same x and z as the rules.
uniform vec2 origin = vec2(0.0);
varying vec2 land;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	land = world.xz - origin;
}

// The path leaves from in front of the archer, at x = 0, and runs straight out to
// the enemy wherever it stands, with a gentle wander. archery_scene.gd's path_x()
// matches it, to keep the grass off it.
float path_x(float z) {
	return target.x * clamp(z / min(target.y, -1.0), 0.0, 1.0) + 0.22 * sin(z * 0.23 + 1.3) * smoothstep(-0.5, -6.0, z) + 0.12 * sin(z * 0.61);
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

	// The mown lane: broad stripes across the range, fading out at the sides.
	float lane = 1.0 - smoothstep(7.0, 11.0, abs(p.x - path_x(p.y)));
	float stripe = smoothstep(0.35, 0.65, abs(fract(p.y / 3.2) * 2.0 - 1.0));
	color *= 1.0 + (stripe - 0.5) * 0.1 * lane * (1.0 - smoothstep(40.0, 120.0, away));

	// A worn path from the archer to the clearing, lighter where most feet go.
	float before = step(target.y - clearing * 0.6, p.y) * step(p.y, path_end);
	float half_width = 0.78 + 0.08 * sin(p.y * 1.7) + 0.05 * sin(p.y * 4.3 + p.x);
	float trail = (1.0 - smoothstep(half_width - 0.22, half_width + 0.12, abs(p.x - path_x(p.y)))) * before;
	vec3 dirt = vec3(0.80, 0.66, 0.46) * (0.9 + 0.12 * fine);
	dirt = mix(dirt, vec3(0.66, 0.53, 0.36), smoothstep(0.2, 0.9, abs(p.x - path_x(p.y)) / half_width) * 0.6);
	float ring = length((p - target) / vec2(1.0, 0.8));
	float edge = ring + 0.18 * sin(atan(p.y - target.y, p.x - target.x) * 6.0) + 0.06 * sin(p.x * 3.1);
	float sand = max(trail, 1.0 - smoothstep(clearing - 0.3, clearing + 0.15, edge));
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
