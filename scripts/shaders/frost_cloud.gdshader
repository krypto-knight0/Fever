shader_type spatial;
// One puff of freezing cloud, for frost_trail.gd: a camera-facing particle with a
// billowing edge, pale where the light falls on top and icy blue underneath. It
// wears away from its edges as the particle's alpha falls.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D noise_texture : repeat_enable, filter_linear;
uniform vec3 light_color : source_color = vec3(0.94, 0.99, 1.0);
uniform vec3 body_color : source_color = vec3(0.56, 0.83, 1.0);
uniform vec3 shade_color : source_color = vec3(0.34, 0.62, 0.95);

global uniform float bloom;
varying flat float seed;

void vertex() {
	seed = fract(float(INSTANCE_ID) * 0.618034);
	mat4 facing = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing * mat4(vec4(size, 0.0, 0.0, 0.0), vec4(0.0, size, 0.0, 0.0), vec4(0.0, 0.0, size, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 at = UV * 0.34 + vec2(seed, seed * 3.7);
	float billow = texture(noise_texture, at + vec2(TIME * 0.12, 0.0)).r;
	float detail = texture(noise_texture, at * 2.1 - vec2(0.0, TIME * 0.2)).r;
	float lumps = billow * 0.78 + detail * 0.22 - 0.5;
	float rim = 1.0 - length(p);
	float body = rim + lumps * 0.9;
	float worn = mix(0.75, 0.08, COLOR.a);
	// The quad's own edge always fades out, however far a lump reaches.
	float alpha = smoothstep(worn, worn + 0.5, body) * smoothstep(0.0, 0.16, rim);
	float lit = clamp(0.5 - p.y * 0.55 + lumps * 1.3, 0.0, 1.0);
	vec3 color = mix(shade_color, body_color, smoothstep(0.05, 0.45, lit));
	color = mix(color, light_color, smoothstep(0.42, 0.85, lit));
	// Its sunlit tops shine a little.
	ALBEDO = color * (1.0 + bloom * 0.3 * smoothstep(0.4, 0.9, lit));
	ALPHA = alpha * min(1.0, COLOR.a * 1.3) * 0.92;
}
