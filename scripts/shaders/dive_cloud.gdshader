shader_type spatial;
render_mode unshaded, world_vertex_coords, shadows_disabled;
#include "res://scripts/shaders/planet.gdshaderinc"

// Real volumes lit from the sun's side, so they turn as the flier circles them. A
// cloud thins out as the camera nears it, instead of filling the screen with white.
uniform vec3 light : source_color = vec3(1.0);
uniform vec3 shadow : source_color = vec3(0.62, 0.74, 0.92);
uniform vec3 mist : source_color;
uniform vec3 sun_direction = vec3(-0.74, 0.21, 0.64);
uniform float drift = 0.0;
varying vec3 facing;
varying vec3 world;

void vertex() {
	VERTEX.x += drift;
	VERTEX.y -= planet_drop(VERTEX.xz);
	facing = NORMAL;
	world = VERTEX;
}

void fragment() {
	vec2 cell = FRAGCOORD.xy;
	float dither = fract(52.9829189 * fract(dot(cell, vec2(0.06711056, 0.00583715))));
	float nearness = smoothstep(4.0, 15.0, distance(world, CAMERA_POSITION_WORLD));
	if (nearness < dither) {
		discard;
	}
	vec3 n = normalize(facing);
	float lit = 0.55 * dot(n, normalize(sun_direction)) + 0.65 * n.y;
	vec3 color = mix(shadow, light, smoothstep(-0.32, 0.24, lit));
	// Turning edges fall into soft shade, which gives the puffs their roundness.
	float edge = 1.0 - clamp(dot(n, normalize(CAMERA_POSITION_WORLD - world)), 0.0, 1.0);
	color = mix(color, shadow, edge * edge * 0.55);
	float haze = smoothstep(90.0, 700.0, length(VERTEX)) * 0.7;
	ALBEDO = mix(color, mist, haze);
}
