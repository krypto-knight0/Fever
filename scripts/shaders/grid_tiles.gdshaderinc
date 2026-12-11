// The glowing tiles behind the indoor minigames, the loading screen and the turn
// banner. All colors are linear.

// How strongly a ring spreading from hit.xy since hit.z moves the tiles at p.
float grid_ring(vec2 p, vec3 hit, float phase) {
	float age = phase - hit.z;
	float front = 45.0 + age * 1190.0;
	return (1.0 - smoothstep(0.0, 134.0, abs(length(p - hit.xy) - front))) * (1.0 - smoothstep(.33, .86, age));
}

// The tiles at `cell`, counted in cells, where a wave of strength `pulse` passes.
// `uv` runs across the whole backdrop and `halo` lights the middle of attention.
vec3 grid_tiles(vec2 cell, vec2 uv, float halo, float pulse, vec3 element, float phase, float bright) {
	vec2 id = floor(cell);
	vec2 local = fract(cell) - .5;
	float seed = fract(sin(dot(id,vec2(41.2,23.73))) * 2537.15);
	float shimmer = .5 + .5*sin(seed*6.283 + phase*1.3 + id.y*.2);
	float half_side = .29 + .088*shimmer + .032*seed + .071*pulse;
	vec2 edge = abs(local) - (half_side - .085);
	float sdf = length(max(edge,vec2(0.))) + min(max(edge.x,edge.y),0.) - .085;
	float tile = 1. - smoothstep(-.012,.012,sdf);
	float glow = .5+.5*sin(uv.y*8.+uv.x*3.+.5*sin(phase*.7));
	vec3 base = mix(vec3(.045,.064,.098),element,.12);
	vec3 light = mix(base,element,.44);
	vec3 ice = mix(element,vec3(1.0),.48);
	vec3 col = mix(base,light,.12+.25*glow+.26*halo);
	col += ice*tile*(.023+.058*shimmer+.049*seed);
	col += ice*pulse*(.052+.235*tile)*(1.+bright);
	// Small, sparse glints sit in the gaps between cells.
	vec2 star = abs(fract(cell+.5)-.5);
	float sparkle = pow(max(0.,cos(phase*1.48 + dot(floor(cell+.5),vec2(7.1,3.63)))),12.);
	col += ice*sparkle*(1.-smoothstep(.04,.12,star.x+star.y+38.*star.x*star.y))*(.72+1.6*bright);
	return col;
}
