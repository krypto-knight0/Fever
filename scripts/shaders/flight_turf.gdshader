shader_type spatial;
#include "res://scripts/shaders/map_daylight.gdshaderinc"

// Lit bluffs in the flight minigame. Their turf takes the battle map's greens
// so it sits under the same blades, and receives the same sun shadows.
uniform sampler2D palette : source_color, filter_nearest;
uniform vec3 mist : source_color;
uniform float density;
varying float top;

void vertex() {
	field_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	top = float(NORMAL.y > 0.98);
}

void fragment() {
	vec3 soil = texture(palette, UV).rgb;
	vec3 turf = vec3(soil.g * 0.70, soil.g * 0.92, soil.g * 0.36);
	float grassy = smoothstep(0.02, 0.12, soil.g - soil.r);
	vec3 color = mix(soil, top > 0.5 ? field_turf(field_position) : turf, grassy);
	ALBEDO = color * (1.0 - density);
	EMISSION = mist * density;
	ROUGHNESS = 0.95;
}
