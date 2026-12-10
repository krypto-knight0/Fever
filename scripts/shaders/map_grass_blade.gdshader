shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled;
#include "res://scripts/shaders/map_daylight.gdshaderinc"
#include "res://scripts/shaders/grass_blade.gdshaderinc"

// Distant bluffs in the flight minigame recede into the mist.
uniform vec3 haze_color : source_color;
uniform float haze = 0.0;
uniform bool animated = true;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float h = UV.y;
	float length_y = length(MODEL_MATRIX[1].xyz);
	vec2 facing = normalize(MODEL_MATRIX[2].xz);
	float gust;
	vec2 bend = grass_bend(root.xz, facing, INSTANCE_CUSTOM, animated ? TIME : 0.0, gust);
	VERTEX.xz += length_y * h * h * bend;
	VERTEX.y -= length_y * h * h * 0.19 * dot(bend, bend);
	NORMAL = normalize(vec3(facing.x, 0.90 + 1.7 * h * length(bend), facing.y));
	field_position = root.xz;
	blade_light = 0.88 + 0.14 * INSTANCE_CUSTOM.g + 0.11 * gust * h;
	if (field_lighting) {
		// Keep the tall silhouette in the orthographic view, but store blade
		// depth in a thin layer below contact shadows and range markings.
		vec3 toward_camera = INV_VIEW_MATRIX[2].xyz;
		VERTEX -= toward_camera * (0.925 * VERTEX.y / toward_camera.y);
	}
}

void fragment() {
	ALBEDO = mix(field_light(blade_color(UV.y)), haze_color, haze);
	ROUGHNESS = 1.0;
}
