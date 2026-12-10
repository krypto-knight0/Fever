shader_type spatial;
#include "res://scripts/shaders/map_daylight.gdshaderinc"
uniform sampler2D palette : source_color, filter_nearest;
varying float turf;

void vertex() {
	field_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	turf = float(NORMAL.y > 0.98);
}

void fragment() {
	vec3 soil = texture(palette, UV).rgb;
	float patch = 0.5 + 0.25 * sin(field_position.x * 2.3 + field_position.y)
		+ 0.25 * cos(field_position.y * 2.1 - field_position.x);
	vec3 shade = mix(vec3(0.64, 0.76, 0.67), vec3(0.71, 0.82, 0.72), patch);
	ALBEDO = field_light(soil * mix(vec3(1.0), shade, turf));
	ROUGHNESS = 0.95;
}
