shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
#include "res://scripts/shaders/grid_tiles.gdshaderinc"

global uniform float bloom;
uniform bool healer;
uniform float phase;
uniform vec4 element : source_color;
// A scored note or gem match stores its playfield coordinates and start time.
uniform vec3 hit0;
uniform vec3 hit1;
uniform vec3 hit2;

void fragment() {
	vec2 p = UV * vec2(720.,1400.);
	vec3 rings = vec3(grid_ring(p, hit0, phase), grid_ring(p, hit1, phase), grid_ring(p, hit2, phase));
	float pulse = min(dot(rings, vec3(1.)), 1.);
	// Offset the sample back toward the source so the tiles push outward.
	vec2 q = p - 21. * (rings.x * normalize((p-hit0.xy)+.001)
		+ rings.y * normalize((p-hit1.xy)+.001)
		+ rings.z * normalize((p-hit2.xy)+.001));
	q.y += 9.0 * phase;
	float halo = 1.-smoothstep(.05,.78,length((UV-vec2(.5,healer ? .49 : .18))*vec2(.85,1.)));
	ALBEDO = grid_tiles(q / (healer ? 77. : 88.), UV, halo, pulse, element.rgb, phase, bloom * .8);
}
