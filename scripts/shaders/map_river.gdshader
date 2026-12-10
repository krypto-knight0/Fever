shader_type spatial;
#include "res://scripts/shaders/map_daylight.gdshaderinc"

uniform sampler2D palette : source_color, filter_nearest;
uniform bool animated = true;
varying vec2 stream;
varying float water;
varying float row;

float hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	field_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	water = float(NORMAL.y > 0.98 && UV.x > 0.125 && UV.x < 0.25);
	// Close the grid's narrow gutter at water level; keep the banks beveled.
	if (water > 0.5) { VERTEX.x *= 1.0 / 0.99; }
	stream = vec2((MODEL_MATRIX * vec4(VERTEX, 1.0)).x, VERTEX.z);
	row = MODEL_MATRIX[3].z;
}

void fragment() {
	vec3 base = texture(palette, UV).rgb;
	if (animated && water > 0.5) {
		float downstream = stream.x - TIME * 0.45;
		float across = stream.y + 0.065 * sin(downstream * 2.6 + row)
			+ 0.029 * sin(downstream * 5.3 - stream.y * 2.0 + row);
		float ribbon = sin(across * 13.0 + 0.7 * sin(downstream * 2.0 + row));
		base = mix(base, vec3(0.25, 0.78, 0.84), 0.13 * smoothstep(-0.4, 0.95, ribbon));

		float lane = floor(across * 2.65);
		float speed = 0.32 + 0.22 * (1.0 - min(abs(lane + 0.5) / 2.5, 1.0));
		float along = (stream.x - TIME * speed) * 0.91 + lane * 0.73 + row;
		float seed = fract(sin(floor(along) * 43.17 + lane * 19.29 + row) * 4375.31);
		float offset = fract(along) - (0.45 + seed * 0.12);
		float taper = 1.0 - smoothstep(0.04, 0.16 + 0.24 * seed, abs(offset));
		float line = abs(fract(across * 2.65) - (0.28 + 0.42 * seed + offset * 0.19));
		float glint = 1.0 - smoothstep(0.018 * taper, 0.055 * taper + 0.048, line);

		// The clock belongs to the drifting streak, even as it crosses a tile edge.
		vec2 streak = vec2(floor(along), lane + row);
		float period = mix(1.9, 3.5, hash(streak + 8.31));
		float phase = TIME / period + hash(streak + 31.7);
		float light = smoothstep(0.06, 0.96, 0.5 - 0.5 * cos(TAU * phase));
		base = mix(base, vec3(0.74, 0.95, 0.96), glint * taper * light * (0.24 + 0.46 * seed));
	}
	ALBEDO = field_light(base);
	ROUGHNESS = 0.95;
}
