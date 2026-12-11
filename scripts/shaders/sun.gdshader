shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float phase;
global uniform float bloom;

void fragment() {
	vec2 p = (UV-.5)*2.;
	float r = length(p);
	float a = atan(p.y,p.x) + phase*.09;
	float ray = pow(max(0.,cos(a*12.)),5.);
	float glow = .52*pow(max(0.,1.-r*r),3.);
	float rays = smoothstep(.51,.58,r)*(1.-smoothstep(.61,.84,r))*ray;
	float disc = 1.-smoothstep(.458,.473,r);
	vec3 sunlight = mix(vec3(1.,.996,.81),vec3(1.,.74,.27),smoothstep(-.43,.47,p.y));
	sunlight = mix(sunlight,vec3(1.,.95,.62),smoothstep(.404,.448,r));
	vec3 halo = mix(vec3(1.,.85,.39),vec3(1.,.98,.75),ray);
	ALBEDO = mix(halo,sunlight,disc) * (1. + .5 * bloom * disc);
	ALPHA = max(disc,glow+.79*rays);
}
