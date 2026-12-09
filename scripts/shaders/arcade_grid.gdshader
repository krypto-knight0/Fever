shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform bool healer;
uniform float phase;
uniform vec4 element : source_color;
// A scored note or gem match stores its playfield coordinates and start time.
uniform vec3 hit0;
uniform vec3 hit1;
uniform vec3 hit2;

float wave(vec2 p, vec3 hit) {
	float age = phase - hit.z;
	float r = length(p - hit.xy);
	float front = 45.0 + age * 1190.0;
	return (1.0 - smoothstep(0.0, 134.0, abs(r - front))) * (1.0 - smoothstep(.33, .86, age));
}

void fragment() {
	vec2 p = UV * vec2(720.,1400.);
	vec2 q = p;
	float pulse = 0.;
	{
		vec3 rings = vec3(wave(p, hit0), wave(p, hit1), wave(p, hit2));
		pulse = min(dot(rings, vec3(1.)), 1.);
		// Offset the sample back toward the source so the tiles push outward.
		q -= 21. * (rings.x * normalize((p-hit0.xy)+.001)
			+ rings.y * normalize((p-hit1.xy)+.001)
			+ rings.z * normalize((p-hit2.xy)+.001));
	}
	q.y += 9.0 * phase;
	vec2 cell = q / (healer ? 77. : 88.);
	vec2 id = floor(cell);
	vec2 local = fract(cell) - .5;
	float seed = fract(sin(dot(id,vec2(41.2,23.73))) * 2537.15);
	float shimmer = .5 + .5*sin(seed*6.283 + phase*1.3 + id.y*.2);
	float half_side = .29 + .088*shimmer + .032*seed + .071*pulse;
	vec2 edge = abs(local) - (half_side - .085);
	float sdf = length(max(edge,vec2(0.))) + min(max(edge.x,edge.y),0.) - .085;
	float tile = 1. - smoothstep(-.012,.012,sdf);
	float glow = .5+.5*sin(UV.y*8.+UV.x*3.+.5*sin(phase*.7));
	float halo = 1.-smoothstep(.05,.78,length((UV-vec2(.5,healer ? .49 : .18))*vec2(.85,1.)));
	vec3 base = mix(vec3(.045,.064,.098),element.rgb,.12);
	vec3 light = mix(base,element.rgb,.44);
	vec3 ice = mix(element.rgb,vec3(1.0),.48);
	vec3 col = mix(base,light,.12+.25*glow+.26*halo);
	col += ice*tile*(.023+.058*shimmer+.049*seed);
	col += ice*pulse*(.052+.235*tile);
	// Small, sparse glints sit in the gaps between cells.
	vec2 star = abs(fract(cell+.5)-.5);
	float sparkle = pow(max(0.,cos(phase*1.48 + dot(floor(cell+.5),vec2(7.1,3.63)))),12.);
	col += ice*sparkle*(1.-smoothstep(.04,.12,star.x+star.y+38.*star.x*star.y))*.72;
	ALBEDO = col;
}
