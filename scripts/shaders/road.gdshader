shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://scripts/shaders/map_daylight.gdshaderinc"

// The crest hides the far slope. Invert road_surface() for the visible
// slope and share road_depth() with the roadside models and lane markers.
uniform float crest_drop;
uniform float scroll;
uniform vec2 lane_width;
uniform float projection_depth;

void fragment() {
	float x = (UV.x - .5) * 720.;
	float crown = crest_drop * (x / 360.) * (x / 360.);
	float height = (UV.y * projection_depth - crown) / (1. - crown);
	if (height < 0.) { discard; }
	float q = sqrt(height);
	float d = .5 * q * (1. + q);
	float w = mix(lane_width.x, lane_width.y, d);
	float lane = abs(x / w);
	float aa = max(fwidth(lane), .004);
	float travel = q - scroll;
	float band = .5 + .5 * cos(travel * 18.85);
	vec2 field = vec2(3.0 + x / w * 0.55, q * 4.3);
	vec3 turf = field_turf(vec2(field.x, travel * 4.3));
	vec3 sand = mix(vec3(.88,.57,.34), vec3(.93,.65,.40),clamp(1.5-lane,0.,1.));
	float dust = smoothstep(.17,.30,abs(fract(lane+.5)-.5));
	sand -= vec3(.031,.032,.019)*dust;
	sand += .015*band;
	float shoulder = smoothstep(1.42-aa,1.42+aa,lane);
	vec3 track = mix(sand,vec3(.74,.42,.26),shoulder);
	// Continuous edge guides and softly spaced lane marks limit peripheral flicker.
	float curb = smoothstep(1.455-aa,1.455+aa,lane);
	track = mix(track,vec3(.98,.86,.61),curb);
	float stripe = 1.0-smoothstep(.017-aa,.017+aa,abs(lane-.5));
	track = mix(track,vec3(1.,.92,.71),stripe*(.34+.54*smoothstep(-.3,.3,cos(travel*31.416))));
	vec3 col = mix(track,turf,smoothstep(1.55-aa,1.55+aa,lane));
	ALBEDO = mix(field_light_at(col, field),vec3(.75,.87,.73),.40*(1.0-smoothstep(0.0,.35,q)));
}
