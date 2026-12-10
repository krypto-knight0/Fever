shader_type spatial;
render_mode unshaded, shadows_disabled;

// Two gives a round pool. Higher values square it off for boards and panels.
uniform float roundness = 2.0;
uniform float opacity = 0.78;

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float radius = pow(pow(p.x, roundness) + pow(p.y, roundness), 1.0 / roundness);
	ALBEDO = vec3(0.07, 0.13, 0.15);
	ALPHA = opacity * (1.0 - smoothstep(0.34, 1.0, radius));
}
