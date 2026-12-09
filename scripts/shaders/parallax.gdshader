shader_type spatial;
render_mode unshaded, cull_disabled;

// Preserve the kit's atlas colors. Only distant scenery receives haze, so the
// game pieces and the HUD stay crisp, including on the compatibility renderer.
uniform sampler2D palette : source_color, filter_nearest;
uniform vec3 mist : source_color;
uniform float density;
varying float haze;

void vertex() {
	// The roadside props move through the mist toward the camera.
	haze = density < 0.0 ? mix(.55, .02, smoothstep(-1.30, .12, MODEL_MATRIX[3].z)) : density;
}

void fragment() {
	vec3 albedo = texture(palette, UV).rgb;
	float sun = clamp(dot(NORMAL, normalize(vec3(-.42, .8, .5))), 0., 1.);
	vec3 lit = albedo * mix(vec3(.68,.73,.81), vec3(1.1,1.08,1.), sun);
	float low = smoothstep(.34, .91, SCREEN_UV.y);
	ALBEDO = mix(lit, mist, haze * (.86 + .14 * low));
}
