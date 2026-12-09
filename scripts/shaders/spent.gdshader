shader_type spatial;
render_mode cull_disabled;
uniform sampler2D palette : source_color, hint_default_white, filter_nearest;
uniform vec4 tint : source_color = vec4(1.0);
void fragment() {
	vec3 source = texture(palette, UV).rgb * tint.rgb;
	float value = dot(source, vec3(.2126, .7152, .0722));
	ALBEDO = vec3(.035 + value * .63);
	ROUGHNESS = 1.0;
}
