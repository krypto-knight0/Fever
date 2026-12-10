shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// A spiral dive ring: a bright band with dashes chasing around it clockwise, as
// seen from behind the flier. The torus lies around its own y axis, with x to the
// screen's right and z up.
uniform vec4 tint : source_color = vec4(1.0);
// The dashes' turn, in radians. Rising turns them clockwise.
uniform float spin = 0.0;
uniform float dashes = 9.0;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float angle = atan(local.z, local.x);
	float band = fract((angle + spin) / TAU * dashes);
	// A sharp leading edge and a softer trailing one, so the dashes read as moving.
	float dash = smoothstep(0.0, 0.08, band) * (1.0 - smoothstep(0.3, 0.62, band));
	vec3 lit = mix(tint.rgb, vec3(1.0), 0.55);
	vec3 color = mix(tint.rgb * 0.72, lit, dash);
	// The tube's edges glow toward the ring's color, its face toward white.
	float facing = abs(normalize(NORMAL).z);
	color = mix(color, tint.rgb * 1.15, pow(1.0 - facing, 2.0) * 0.5);
	ALBEDO = color;
	ALPHA = tint.a;
}
