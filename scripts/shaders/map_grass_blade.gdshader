shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled;
#include "res://scripts/shaders/map_daylight.gdshaderinc"

uniform vec4 root_green : source_color = vec4(0.38, 0.55, 0.23, 1.0);
uniform vec4 tip_green : source_color = vec4(0.66, 0.80, 0.37, 1.0);
varying float blade_light;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float h = UV.y;
	float length_y = length(MODEL_MATRIX[1].xyz);
	vec2 facing = normalize(MODEL_MATRIX[2].xz);
	vec2 wind_dir = vec2(0.94, 0.34);
	float along = dot(root.xz, wind_dir);
	float crosswind = dot(root.xz, vec2(-wind_dir.y, wind_dir.x));
	float wave = 1.65 * along - TIME * 1.28 + sin(crosswind * 1.18);
	float gust = smoothstep(-0.62, 1.0, sin(wave) + 0.30 * sin(wave * 1.73 + crosswind));
	vec2 natural_bend = facing * mix(0.15, 0.58, INSTANCE_CUSTOM.r);
	vec2 wind = wind_dir * (0.08 + 0.51 * gust);
	wind.y += 0.06 * sin(TIME * 2.75 + INSTANCE_CUSTOM.b * TAU + along);
	vec2 bend = natural_bend + wind;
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
	ALBEDO = field_light(mix(root_green.rgb, tip_green.rgb, smoothstep(0.02, 0.96, UV.y)) * blade_light);
	ROUGHNESS = 1.0;
}

// Thin leaves transmit part of the light from their back face.
void light() {
	float diffuse = 0.58 + 0.42 * abs(dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * diffuse / PI;
}
