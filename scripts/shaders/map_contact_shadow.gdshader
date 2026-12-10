shader_type spatial;
render_mode unshaded, shadows_disabled;

void fragment() {
	float radius = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.07, 0.13, 0.15);
	ALPHA = 0.78 * (1.0 - smoothstep(0.34, 1.0, radius));
}
