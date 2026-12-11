shader_type canvas_item;
#include "res://scripts/shaders/grid_tiles.gdshaderinc"

// The indoor minigames' tiles on the canvas, for tile_grid.gd. Positions are in
// canvas pixels from `center`, shrunk by `zoom`.
global uniform float bloom;
uniform vec2 area = vec2(720.0, 1400.0);
uniform vec2 center = vec2(360.0, 700.0);
uniform float zoom = 1.0;
uniform float phase = 0.0;
uniform float drift = 9.0;
uniform vec4 element : source_color = vec4(0.39, 0.74, 1.0, 1.0);
// A ring spreads from hit.xy at hit.z.
uniform vec3 hit = vec3(0.0, 0.0, -10.0);
// Where upright waves traveling to the right are now, across the canvas.
uniform vec3 sweep = vec3(-10000.0);
// How far each wave's top runs ahead of its foot, so it doesn't cross dead upright.
uniform float lean = 0.0;

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

vec3 to_srgb(vec3 c) {
	return mix(1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, c * 12.92, lessThan(c, vec3(0.0031308)));
}

// A steep front with a tail behind it.
float upright(float x, float front) {
	float behind = front - x;
	return smoothstep(-46.0, 0.0, behind) * (1.0 - smoothstep(0.0, 150.0, behind));
}

void fragment() {
	vec2 spot = UV * area - center;
	vec2 p = spot / zoom;
	float ring = grid_ring(p, hit, phase);
	float along = spot.x + lean * spot.y;
	float wall = min(1.0, upright(along, sweep.x) + upright(along, sweep.y) + upright(along, sweep.z));
	vec2 q = p - 21.0 * (ring * normalize(p - hit.xy + .001) + vec2(1.3 * wall, 0.0));
	q.y += drift * phase;
	vec2 uv = p / vec2(720.0, 1400.0) + 0.5;
	float halo = 1.0 - smoothstep(0.05, 0.78, length((uv - 0.5) * vec2(0.85, 1.0)));
	// Half a cell over, so a short strip has a whole row along its middle.
	vec3 tiles = grid_tiles(q / 88.0 + 0.5, uv, halo, min(1.0, ring + wall), to_linear(element.rgb), phase, 0.35 + 0.65 * bloom);
	COLOR = vec4(to_srgb(tiles), COLOR.a);
}
