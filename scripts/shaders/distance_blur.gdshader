shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

// A light blur over the whole screen, growing with distance from the camera.
uniform sampler2D scene_color : hint_screen_texture, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest;
uniform float near_distance = 16.0;
uniform float far_distance = 46.0;
// As a share of the screen's height.
uniform float reach = .0024;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(scene_depth, SCREEN_UV).x;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
	// The sky itself, at no depth, stays crisp.
	float away = depth > 0.0 ? smoothstep(near_distance, far_distance, -view.z / view.w) : 0.0;
	vec3 color = texture(scene_color, SCREEN_UV).rgb;
	if (away > .01) {
		vec2 step_size = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * reach * away;
		vec3 total = color * 2.0;
		const vec2 DIRECTIONS[6] = vec2[6](vec2(1.0, 0.0), vec2(.5, .87), vec2(-.5, .87), vec2(-1.0, 0.0), vec2(-.5, -.87), vec2(.5, -.87));
		for (int i = 0; i < 6; i++) {
			total += texture(scene_color, SCREEN_UV + DIRECTIONS[i] * step_size).rgb;
		}
		color = total / 8.0;
	}
	ALBEDO = color;
}
