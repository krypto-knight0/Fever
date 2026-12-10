shader_type spatial;
render_mode world_vertex_coords;

// Trees, hills and mountains around the archery range. As in the spiral dive, the
// pack's bright yellow grass is pulled toward the ground's green, and distance
// fades everything into the sky.
uniform sampler2D palette : source_color, filter_nearest;
uniform bool painted = true;
// The forest pack paints real bark and leaves, so it keeps its own colors.
uniform bool remap = true;
uniform vec3 mist : source_color;
uniform float haze_near = 40.0;
uniform float haze_far = 330.0;
varying vec3 tone;
varying vec3 world;

void vertex() {
	tone = COLOR.rgb;
	world = VERTEX;
}

void fragment() {
	vec3 color = tone;
	if (painted) {
		color = texture(palette, UV).rgb;
	}
	if (painted && remap) {
		float yellow = smoothstep(0.1, 0.3, min(color.r, color.g) - color.b);
		color = mix(color, vec3(0.3, 0.46, 0.16) * (0.75 + 0.35 * color.g), yellow);
		float earth = smoothstep(0.08, 0.2, color.r - color.g) * (1.0 - yellow);
		color = mix(color, vec3(0.26, 0.38, 0.17), earth);
	}
	float haze = smoothstep(haze_near, haze_far, distance(world, CAMERA_POSITION_WORLD)) * 0.86;
	ALBEDO = color * (1.0 - haze);
	EMISSION = mist * haze;
	ROUGHNESS = 0.95;
}
