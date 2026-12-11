shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// A spiral dive ring: a bright band with dashes chasing around it clockwise, as
// seen from behind the flier. The torus lies around its own y axis, with x to the
// screen's right and z up.
uniform vec4 tint : source_color = vec4(1.0);
// The dashes' turn, in radians. Rising turns them clockwise.
uniform float spin = 0.0;
uniform float dashes = 9.0;
// How hard it burns with bloom on. Yellow and white look far brighter than red and
// green at the same strength, so each color has its own.
uniform float burn = 1.0;
global uniform float bloom;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float angle = atan(local.z, local.x);
	float band = fract((angle + spin) / TAU * dashes);
	// A sharp leading edge and a softer trailing one, so the dashes read as moving.
	float dash = smoothstep(0.0, 0.08, band) * (1.0 - smoothstep(0.3, 0.62, band));
	// The harder a ring burns, the purer its color, or its glow would wash out to white.
	float pure = bloom * min(burn, 1.0);
	vec3 hue = pow(tint.rgb, vec3(1.0 + 0.5 * pure));
	vec3 lit = mix(hue, vec3(1.0), mix(0.55, 0.3 - 0.24 * pure, bloom));
	vec3 color = mix(hue * 0.72, lit, dash);
	// The tube's edges glow toward the ring's color, its face toward white.
	float facing = abs(normalize(NORMAL).z);
	color = mix(color, tint.rgb * 1.15, pow(1.0 - facing, 2.0) * 0.5);
	// The dashes burn brighter than white, and bloom.
	ALBEDO = color * (1.0 + bloom * burn * (0.2 + 0.75 * dash));
	ALPHA = tint.a;
}
