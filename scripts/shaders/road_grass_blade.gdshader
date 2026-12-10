shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled;
#include "res://scripts/shaders/map_daylight.gdshaderinc"
#include "res://scripts/shaders/grass_blade.gdshaderinc"

// The battle map's blades on the charge road. Each root holds a lane offset
// and a place along the course, and rides road_surface() toward the viewer.
const float WRAP = 1.3;
uniform float stage_x;
uniform float scroll;
uniform vec2 lane_width;
uniform float crest_drop;
uniform float road_horizon;
uniform float road_run;
varying float mist;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float lane = root.x - stage_x;
	float q = fract(root.y + scroll / WRAP) * WRAP;
	float depth = 0.5 * q * (1.0 + q);
	float screen_x = lane * mix(lane_width.x, lane_width.y, depth);
	float across = screen_x / 360.0;
	float drop = crest_drop * across * across;
	float screen_y = road_horizon + drop + (road_run - drop) * q * q;
	float h = UV.y;
	float size = (0.6 + 2.0 * depth) * smoothstep(0.0, 0.06, q);
	float length_y = length(MODEL_MATRIX[1].xyz);
	vec2 facing = normalize(MODEL_MATRIX[2].xz);
	float gust;
	vec2 bend = grass_bend(vec2(lane, q * 4.3 - scroll * 4.3), facing, INSTANCE_CUSTOM, TIME, gust);
	vec3 blade = VERTEX - root;
	blade.x += length_y * h * h * bend.x;
	blade.y -= length_y * h * h * 0.19 * dot(bend, bend);
	VERTEX = vec3(stage_x + screen_x * 0.01 + blade.x * size, (700.0 - screen_y) * 0.01 + blade.y * size, root.z + q * 0.3);
	NORMAL = normalize(vec3(facing.x, 0.90 + 1.7 * h * length(bend), facing.y));
	field_position = vec2(3.0 + lane * 0.55, q * 4.3);
	blade_light = 0.88 + 0.14 * INSTANCE_CUSTOM.g + 0.11 * gust * h;
	mist = 0.40 * (1.0 - smoothstep(0.0, 0.35, q));
}

void fragment() {
	ALBEDO = mix(field_light(blade_color(UV.y)), vec3(.75,.87,.73), mist);
	ROUGHNESS = 1.0;
}
