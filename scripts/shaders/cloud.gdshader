shader_type spatial;
render_mode unshaded;
uniform vec3 shadow : source_color = vec3(0.71, 0.87, 0.95);
uniform vec3 light : source_color = vec3(1.0);
varying float height;
void vertex() {
	height = VERTEX.y;
}
void fragment() {
	float highlights = smoothstep(-0.15, 0.23, height + NORMAL.y * 0.095);
	ALBEDO = mix(shadow, light, 0.23 + 0.77*highlights);
}
