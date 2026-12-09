shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color;
uniform float tier = 1.0;
uniform float flare = 0.0;

void fragment() {
	float phase = UV.x + TIME * (.58 + .075 * tier);
	float tail = fract(phase * 2.0);
	float end_fade = smoothstep(.05, .44, tail) * (1.0 - smoothstep(.82, .99, tail));
	float height = .53 + .30 * sin(phase * 6.28318) - .14 * tail;
	float distance_to_wisp = abs(UV.y - height) / (1.0 + flare * 1.8);
	float core = 1.0 - smoothstep(.008, .035, distance_to_wisp);
	float glow = 1.0 - smoothstep(.035, .115, distance_to_wisp);
	ALBEDO = mix(tint.rgb, vec3(1.0), core * .60 + flare * .24);
	ALPHA = end_fade * (core * .72 + glow * (.28 + flare * .32));
}
