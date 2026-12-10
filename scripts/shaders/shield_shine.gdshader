shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

// Laid over a flying shield: a soft white pulse, and a bright glint that sweeps
// across the face now and then, inviting a swipe.
uniform float clock = 0.0;
// Each shield's own place in the rhythm, from 0 to 1.
uniform float seed = 0.0;
// The mesh's bounds, so the glint crosses the whole face whatever the model.
uniform vec3 center = vec3(0.0);
uniform vec3 extent = vec3(1.0);
varying vec3 local;

void vertex() {
	local = (VERTEX - center) / max(extent, vec3(0.0001));
}

void fragment() {
	// The glint runs diagonally across the face, once a cycle, then rests.
	float cycle = fract(clock * 0.8 + seed);
	float sweep = mix(-1.4, 2.4, cycle);
	float across = local.x + local.y;
	float glint = exp(-pow((across - sweep) * 3.2, 2.0));
	float pulse = 0.14 + 0.1 * sin(clock * 6.0 + seed * 6.28);
	// Edges catch more light.
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.0);
	ALBEDO = vec3(1.0);
	ALPHA = clamp(glint * 0.8 + pulse + rim * 0.3, 0.0, 1.0);
}
