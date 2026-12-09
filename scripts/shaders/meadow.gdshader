shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float clearing_y;

// A foreshortened clearing with a warm path and soft bands of grass.
void fragment() {
	float y = UV.y;
	float x = UV.x - .5;
	float grass = .5 + .5*cos(y*27.0 + x*2.6);
	vec3 turf = mix(vec3(.43,.72,.29), vec3(.54,.79,.35), grass);
	float path = abs(x + .034*sin(8.0*y)) / (.078 + .38*y);
	float clearing = length(vec2(x, (y-clearing_y)*2.95)) / (.22+.67*clearing_y);
	float edge = min(clearing, path) + .022*sin(51.*x+12.*y) + .015*cos(85.*y);
	vec3 sand = mix(vec3(.97,.78,.49), vec3(.93,.69,.42),smoothstep(.64,.95,edge));
	vec3 col = mix(sand, turf, smoothstep(.98,1.01,edge));
	ALBEDO = mix(col,vec3(.79,.89,.69),.38*(1.-smoothstep(.0,.19,y)));
}
