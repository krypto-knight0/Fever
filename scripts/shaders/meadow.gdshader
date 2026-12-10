shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://scripts/shaders/map_daylight.gdshaderinc"
#include "res://scripts/shaders/meadow_ground.gdshaderinc"

// A foreshortened clearing with a warm path, under the map's grass and clouds.
// How much wider than the standard clearing this quad is.
uniform float width_share = 1.0;

void fragment() {
	float y = UV.y;
	float x = (UV.x - .5) * width_share;
	vec2 field = meadow_field(x, y);
	float edge = meadow_edge(x, y);
	vec3 sand = mix(vec3(.97,.78,.49), vec3(.93,.69,.42),smoothstep(.64,.95,edge));
	vec3 col = mix(sand, field_turf(field), smoothstep(.98,1.01,edge));
	ALBEDO = mix(field_light_at(col, field),vec3(.79,.89,.69),.38*(1.-smoothstep(.0,.19,y)));
}
