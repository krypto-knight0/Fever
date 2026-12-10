shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never;
// The first fragment of a shadow marks the stencil, so overlapping faces and
// neighbouring props darken the ground only once, like a real shadow map.
stencil_mode read, write, compare_not_equal, 1;

// Shadows thin into the mist above the stage horizon line.
uniform float horizon_y = 2.58;
varying float world_y;

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	ALBEDO = vec3(0.07, 0.13, 0.15);
	ALPHA = 0.36 * (1.0 - 0.6 * smoothstep(horizon_y - 1.1, horizon_y, world_y));
}
