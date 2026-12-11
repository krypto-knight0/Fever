shader_type spatial;
render_mode cull_disabled;

// The river in the healer's crossing: deep in the middle, paler toward each bank,
// with streaks of light drifting on it and foam where it meets the land. Opaque,
// so whatever sinks under it is gone from sight.
uniform vec4 deep : source_color = vec4(.13, .42, .62, 1.0);
uniform vec4 shallow : source_color = vec4(.33, .69, .79, 1.0);
uniform vec4 foam : source_color = vec4(.9, .97, 1.0, 1.0);
uniform float clock = 0.0;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	// UV.y runs across the river, bank to bank.
	float bank = min(UV.y, 1.0 - UV.y);
	vec3 color = mix(shallow.rgb, deep.rgb, smoothstep(0.0, .3, bank));
	float ripple = sin(p.x * 2.6 - clock * 1.6 + sin(p.y * 4.1 + clock * .9) * 1.7);
	float sheen = smoothstep(.9, 1.0, ripple) * smoothstep(.03, .14, bank);
	color = mix(color, foam.rgb, sheen * .22);
	color = mix(color, foam.rgb, smoothstep(.035, .0, bank) * .85);
	ALBEDO = color;
	// Matte enough that the low sun doesn't blaze off it.
	ROUGHNESS = .55;
	SPECULAR = .25;
}
