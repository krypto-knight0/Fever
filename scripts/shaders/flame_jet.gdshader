shader_type spatial;
// A jet of flame, for flap_burst.gd: a white-hot core roaring straight out of the
// nozzle at UV.y 0, tearing into orange and red tongues toward the tip. `spent` burns
// it out from the edges in.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D noise_texture : repeat_enable, filter_linear;
uniform float seed = 0.0;
uniform float spent = 0.0;
global uniform float bloom;

void fragment() {
	float along = UV.y;
	// Streaks drawn out along the jet, racing down it.
	vec2 stream = vec2(UV.x * 0.9 + seed, along * 0.42 - TIME * 3.1);
	float rough = texture(noise_texture, stream).r - 0.5;
	float fine = texture(noise_texture, stream * vec2(2.3, 1.9) + 0.31).r - 0.5;
	float torn = (rough * 1.5 + fine * 0.8) * (0.15 + 1.25 * along);
	float across = abs(UV.x * 2.0 - 1.0 + rough * 0.5 * along);
	float wide = mix(0.42, 0.78, smoothstep(0.0, 0.28, along)) * pow(max(1.0 - along, 0.0), 0.62) + 0.001;
	float flame = 1.0 - across / wide + torn - spent * 0.7;
	// Its own heat falls off toward the tip and the edges.
	float heat = flame * 0.95 + 0.2 - along * 0.95;
	vec3 color = mix(vec3(0.72, 0.03, 0.0), vec3(1.0, 0.17, 0.01), smoothstep(-0.35, 0.05, heat));
	color = mix(color, vec3(1.0, 0.55, 0.06), smoothstep(0.1, 0.5, heat));
	color = mix(color, vec3(1.0, 0.93, 0.62), smoothstep(0.5, 0.85, heat));
	ALBEDO = color * (1.0 + bloom * (0.25 + 0.8 * smoothstep(0.3, 0.9, heat)));
	ALPHA = smoothstep(0.0, 0.16, flame) * smoothstep(0.0, 0.05, along) * smoothstep(1.0, 0.9, along) * (1.0 - spent * spent);
}
