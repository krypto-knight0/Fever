shader_type spatial;
#include "res://scripts/shaders/map_daylight.gdshaderinc"
uniform sampler2D palette : source_color, filter_nearest;
uniform bool animated = true;
global uniform float bloom;
varying vec3 local_position;
varying float phase;

void vertex() {
	local_position = VERTEX;
	field_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	phase = dot(MODEL_MATRIX[3].xz, vec2(1.27, 0.81));
}

void fragment() {
	vec3 stone = texture(palette, UV).rgb;
	// The pointed orange panels sit in front of the two lower gate towers.
	vec2 offset = vec2(abs(local_position.x) - 0.44, local_position.y - 0.51);
	float depth = local_position.z - 0.675;
	float halo = 1.0 - smoothstep(0.30, 1.0, length(vec3(offset / vec2(0.25, 0.36), depth / 0.24)));
	float pane = float(abs(offset.x) < 0.09 && abs(offset.y) < 0.19 && abs(depth) < 0.042
		&& UV.x > 0.25 && UV.x < 0.375 && UV.y > 0.80);
	float pulse = 0.5 + 0.5 * sin(TIME * 1.65 + phase + 0.36 * sign(local_position.x));
	float warmth = animated ? 0.42 + 0.58 * pulse : 0.0;
	float core = 1.0 - smoothstep(0.08, 1.0, length(offset / vec2(0.085, 0.17)));
	ALBEDO = field_light(stone);
	EMISSION = warmth * (pane * (1.0 + 1.6 * bloom) * (vec3(0.82, 0.45, 0.12) + core * vec3(0.18, 0.24, 0.14))
		+ halo * halo * vec3(0.63, 0.24, 0.055));
	ROUGHNESS = 0.95;
}
