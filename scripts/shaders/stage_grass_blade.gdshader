shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled;
#include "res://scripts/shaders/map_daylight.gdshaderinc"
#include "res://scripts/shaders/grass_blade.gdshaderinc"
#include "res://scripts/shaders/meadow_ground.gdshaderinc"

// The battle map's blades, standing on the clearing painted by meadow.gdshader.
uniform float stage_x;
varying float mist;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float x = (root.x - stage_x) / 7.5;
	float y = (2.6 - root.y) / 9.75;
	float h = UV.y;
	float length_y = length(MODEL_MATRIX[1].xyz);
	vec2 facing = normalize(MODEL_MATRIX[2].xz);
	float gust;
	// Height on screen stands in for depth, so gusts roll toward the viewer.
	vec2 bend = grass_bend(vec2(x, y) * vec2(7.5, 16.0), facing, INSTANCE_CUSTOM, TIME, gust);
	vec3 blade = VERTEX - root;
	blade.x += length_y * h * h * bend.x;
	blade.y -= length_y * h * h * 0.19 * dot(bend, bend);
	// Blades shorten into the sand as the clearing moves.
	float growth = smoothstep(0.97, 1.14, meadow_edge(x, y));
	VERTEX = root + vec3(blade.xy * growth, 0.0);
	NORMAL = normalize(vec3(facing.x, 0.90 + 1.7 * h * length(bend), facing.y));
	field_position = meadow_field(x, y);
	blade_light = 0.88 + 0.14 * INSTANCE_CUSTOM.g + 0.11 * gust * h;
	mist = 0.38 * (1.0 - smoothstep(0.0, 0.19, y));
}

void fragment() {
	ALBEDO = mix(field_light(blade_color(UV.y)), vec3(.79,.89,.69), mist);
	ROUGHNESS = 1.0;
}
