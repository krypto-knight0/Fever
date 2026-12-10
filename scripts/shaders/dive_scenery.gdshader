shader_type spatial;
render_mode world_vertex_coords;
#include "res://scripts/shaders/planet.gdshaderinc"

// Mountains, hills and forests. The pack's bright yellow grass is pulled toward
// the ground's green so its tiles settle into the land they stand on.
uniform sampler2D palette : source_color, filter_nearest;
uniform bool painted = true;
uniform vec3 mist : source_color;
varying vec3 tone;

void vertex() {
	VERTEX.y -= planet_drop(VERTEX.xz);
	tone = COLOR.rgb;
}

void fragment() {
	vec3 color = tone;
	if (painted) {
		color = texture(palette, UV).rgb;
		float yellow = smoothstep(0.1, 0.3, min(color.r, color.g) - color.b);
		color = mix(color, vec3(0.3, 0.46, 0.16) * (0.75 + 0.35 * color.g), yellow);
		// The tiles' orange earth sides would read as walls on open ground.
		float earth = smoothstep(0.08, 0.2, color.r - color.g) * (1.0 - yellow);
		color = mix(color, vec3(0.26, 0.38, 0.17), earth);
	}
	float haze = smoothstep(120.0, 900.0, length(VERTEX)) * 0.82;
	ALBEDO = color * (1.0 - haze);
	EMISSION = mist * haze;
	ROUGHNESS = 0.95;
}
