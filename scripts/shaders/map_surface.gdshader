shader_type spatial;
#include "res://scripts/shaders/map_daylight.gdshaderinc"
uniform sampler2D palette : source_color, filter_nearest;

void vertex() {
	field_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	ALBEDO = field_light(texture(palette, UV).rgb);
	ROUGHNESS = 0.95;
}
