shader_type spatial;
#include "res://scripts/shaders/map_daylight.gdshaderinc"

uniform sampler2D palette : source_color, filter_nearest;
uniform int plant = 0; // Tree, grass tuft, or flower cluster.
uniform bool animated = true;

void vertex() {
	field_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec3 root = MODEL_MATRIX[3].xyz;
	float breeze = TIME * 1.85 - dot(root.xz, vec2(1.1, 0.63));
	float wind = sin(breeze) + 0.35 * sin(1.72 * breeze + root.z);
	if (!animated) {
		// Standing still at rest, rather than frozen partway through a gust.
	} else if (plant == 2) {
		// The Kenney mesh contains three blossoms. Each turns about its own stem.
		vec2 pivot = vec2(-0.22, -0.10);
		vec2 second = vec2(0.09, 0.215);
		vec2 third = vec2(0.21, -0.21);
		if (distance(VERTEX.xz, second) < distance(VERTEX.xz, pivot)) { pivot = second; }
		if (distance(VERTEX.xz, third) < distance(VERTEX.xz, pivot)) { pivot = third; }
		float turn = TIME * (0.78 + pivot.x * 0.9) + dot(root.xz, vec2(2.1, 0.9));
		mat2 spin = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
		VERTEX.xz = pivot + spin * (VERTEX.xz - pivot);
		NORMAL.xz = spin * NORMAL.xz;
	} else {
		vec3 direction = normalize(vec3(1.0, 0.0, 0.35));
		vec2 local_wind = vec2(dot(normalize(MODEL_MATRIX[0].xyz), direction),
			dot(normalize(MODEL_MATRIX[2].xyz), direction));
		float height = max(VERTEX.y, 0.0);
		float bend = plant == 0 ? 0.064 : 0.98;
		VERTEX.xz += local_wind * bend * wind * height * height;
		NORMAL.y -= 2.0 * height * bend * wind * dot(local_wind, NORMAL.xz);
		NORMAL = normalize(NORMAL);
	}
}

void fragment() {
	ALBEDO = field_light(texture(palette, UV).rgb);
	ROUGHNESS = 0.95;
}
