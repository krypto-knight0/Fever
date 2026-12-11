shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// The glow around a spiral dive ring, on a square in the ring's own plane: a soft
// halo, and comets sweeping clockwise along the band with fading tails.
uniform vec4 tint : source_color = vec4(1.0);
uniform float spin = 0.0;
// The band's radius, as a share of the square's half width.
uniform float band = 0.72;
// How bright the halo is, beyond its resting glow.
uniform float flare = 0.0;
uniform float burn = 1.0;
global uniform float bloom;
varying vec2 local;

void vertex() {
	local = VERTEX.xy;
}

void fragment() {
	// The quad is 2 units wide, so local runs from -1 to 1.
	float r = length(local);
	float d = r - band;
	float halo = exp(-d * d / 0.005) * 0.2 + exp(-d * d / 0.03) * 0.09;
	float angle = atan(local.y, local.x);
	// Rising spin moves each head toward smaller angles: clockwise. The tail trails
	// behind it, at larger angles.
	float phase = fract((angle + spin * 1.4) / TAU * 3.0);
	float comet = pow(1.0 - phase, 5.0) * exp(-d * d / 0.0025);
	float light = halo * (1.0 + flare) + comet * 0.5;
	light *= 1.0 - smoothstep(0.85, 1.0, r);
	light *= mix(1.0, 0.45 + 0.55 * burn, bloom);
	ALBEDO = tint.rgb * (1.0 + bloom * burn * comet);
	ALPHA = clamp(light * tint.a, 0.0, 1.0);
}
