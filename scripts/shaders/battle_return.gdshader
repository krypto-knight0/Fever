shader_type canvas_item;
render_mode unshaded;

// A full-frame dissolve on entry keeps both live cameras visible.
// On return, reveal the battle at the combatants first.
uniform bool entering = false;
uniform float progress = 0.0;
uniform vec2 focus = vec2(.5);

void fragment() {
	vec4 scene = texture(TEXTURE, UV);
	if (entering) {
		scene.a *= smoothstep(0.0, 1.0, progress);
	} else {
		vec2 aspect = vec2(720.0 / 1400.0, 1.0);
		float radius = length((UV - focus) * aspect);
		float extent = length(max(focus, 1.0 - focus) * aspect);
		float edge = mix(-.17, extent + .17, progress);
		float cover = smoothstep(edge - .17, edge + .17, radius);
		scene.a *= mix(cover, 1.0 - progress, .10);
	}
	COLOR = scene;
}
