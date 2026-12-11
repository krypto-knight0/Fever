shader_type spatial;
#include "res://scripts/shaders/map_daylight.gdshaderinc"

// The dirt road in the healer's crossing: packed earth worn smooth and dark down the
// middle of each lane where the barrels roll, a scruffy grassy ridge between lanes,
// pebbles and cracks. At both verges the meadow creeps in along a ragged line, where the
// road gives way to the ground beneath, so the grass there is the meadow's own; the
// scene grows its blades up to the same line (crossing_scene.gd's verge_reach()).
uniform vec4 earth : source_color = vec4(.64, .48, .31, 1.0);
uniform vec4 dust : source_color = vec4(.79, .65, .45, 1.0);
uniform vec4 track : source_color = vec4(.5, .36, .23, 1.0);
uniform vec4 stone : source_color = vec4(.66, .64, .6, 1.0);
uniform float lanes = 4.0;
// The road's middle, down the field, to tell its near verge from its far one.
uniform float middle_z = -3.75;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash2(vec2 p) {
	return vec2(hash(p), hash(p + vec2(17.3, 41.9)));
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return noise(p) * .5 + noise(p * 2.1 + 3.7) * .3 + noise(p * 4.3 + 9.1) * .2;
}

// Pebbles on a jittered grid: how much of one covers this spot, and its lit side.
vec2 pebbles(vec2 p, float density) {
	vec2 cell = floor(p);
	float cover = 0.0;
	float lit = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			vec2 r = hash2(c);
			if (r.x > density) {
				continue;
			}
			vec2 middle = c + .2 + .6 * hash2(c + 5.1);
			vec2 d = (p - middle) / vec2(1.0, .75);
			float size = .17 + .14 * r.y;
			float inside = 1.0 - smoothstep(size * .8, size, length(d));
			if (inside > cover) {
				cover = inside;
				// Lit from the far side, where the sun is.
				lit = clamp(.55 - d.y / size * .6 + d.x / size * .2, 0.0, 1.0);
			}
		}
	}
	return vec2(cover, lit);
}

void fragment() {
	vec2 p = world.xz;
	// UV.y runs across the road; each lane's middle is where the barrels roll.
	float across = UV.y * lanes;
	float lane = fract(across);
	float middle = abs(lane - .5);
	float wobble = .04 * sin(p.x * .9 + floor(across) * 2.3) + .03 * sin(p.x * 2.3);

	float n = fbm(p * 1.6);
	vec3 color = mix(earth.rgb, dust.rgb, smoothstep(.25, .8, n));
	// Fine grit.
	color *= .93 + .14 * noise(p * 14.0);

	// The worn track: darker, smoother, with faint lines along it from the rolling.
	float worn = 1.0 - smoothstep(.17, .3, middle + wobble);
	vec3 rolled = track.rgb * (.92 + .1 * fbm(p * vec2(.6, 7.0)));
	rolled *= 1.0 - .06 * smoothstep(.6, 1.0, sin(lane * 60.0 + noise(p * 3.0) * 4.0));
	color = mix(color, rolled, worn * .8);

	// A low ridge between lanes, lighter and tufted with grass.
	float ridge = smoothstep(.36, .5, middle + wobble * .6);
	color = mix(color, dust.rgb * 1.05, ridge * .5);
	float tufts = smoothstep(.62, .78, fbm(p * 3.1 + 7.0)) * ridge;
	color = mix(color, field_turf(p) * (.85 + .3 * noise(p * 9.0)), tufts * .9);

	// Hairline cracks in the dry earth, away from the track.
	float crack = 1.0 - smoothstep(.0, .025, abs(fbm(p * 1.7 + 11.0) - .5));
	color *= 1.0 - .16 * crack * smoothstep(.45, .7, noise(p * .8 + 3.0)) * (1.0 - worn) * (1.0 - tufts);

	// Pebbles kicked to the sides of each track, few on it.
	vec2 stones = pebbles(p * 4.2, mix(.32, .06, worn));
	vec3 pebble = stone.rgb * (.62 + .5 * stones.y) * (.85 + .3 * hash(floor(p * 4.2)));
	// A soft shadow under each.
	vec2 under = pebbles(p * 4.2 + vec2(0.0, -.22), mix(.32, .06, worn));
	color *= 1.0 - .25 * under.x * (1.0 - stones.x);
	color = mix(color, pebble, stones.x * (1.0 - tufts));

	// The meadow at both verges, with a darker lip where it meets the road. How far it
	// reaches in, in lanes, matches verge_reach() in crossing_scene.gd.
	float verge = min(UV.y, 1.0 - UV.y) * lanes;
	float side = p.y > middle_z ? 1.0 : -1.0;
	float reach = .2 + .09 * sin(p.x * 1.9 + side * 2.0) + .05 * sin(p.x * 4.7 + 1.3 + side * .7);
	if (verge < reach) {
		discard;
	}
	color *= 1.0 - .32 * (1.0 - smoothstep(reach, reach + .14, verge));
	// A few crumbs of earth at the very edge.
	color = mix(color, dust.rgb * .8, (1.0 - smoothstep(reach, reach + .03, verge)) * .5);

	ALBEDO = color;
	ROUGHNESS = .95;
	SPECULAR = .2;
}
