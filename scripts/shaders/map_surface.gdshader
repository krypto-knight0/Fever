shader_type spatial;
#include "res://scripts/shaders/map_daylight.gdshaderinc"
uniform sampler2D palette : source_color, filter_nearest;
// Bare ground stands in for turf at this shade when grass is turned off.
uniform vec3 tint = vec3(1.0);

void vertex() {
	field_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	ALBEDO = field_light(texture(palette, UV).rgb * tint);
	ROUGHNESS = 0.95;
}
