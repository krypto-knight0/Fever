shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float progress : hint_range(0.0, 1.0);
global uniform float bloom;
varying float height;

void vertex() {
	height = VERTEX.y + 0.5;
	VERTEX.xz *= mix(0.94, 1.17, progress);
}

void fragment() {
	float front = mix(0.03, 1.12, progress);
	float band = 1.0 - smoothstep(0.02, 0.10, abs(height - front));
	float glow = 1.0 - smoothstep(0.035, 0.25, abs(height - front + 0.08));
	float fade = smoothstep(0.0, 0.09, progress) * (1.0 - smoothstep(0.63, 1.0, progress));
	ALBEDO = mix(vec3(0.12, 0.96, 0.43), vec3(0.60, 1.0, 0.75), band) * (1.0 + 1.4 * bloom);
	ALPHA = fade * (0.49 * band + 0.23 * glow);
}
