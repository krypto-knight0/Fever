shader_type spatial;
#include "res://scripts/shaders/map_daylight.gdshaderinc"
#include "res://scripts/shaders/planet.gdshaderinc"

// The land under the spiral dive. Broad fields give a sense of height from far
// up, a sandy clearing marks the enemy, and distance fades into the sky.
uniform vec3 mist : source_color;
uniform vec2 center;
uniform sampler2D land_map : filter_linear, repeat_disable;
uniform float map_reach = 1200.0;
varying vec2 land;

void vertex() {
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	land = world.xz - center;
	VERTEX.y -= planet_drop(world.xz);
}

void fragment() {
	vec2 painted = texture(land_map, land / (map_reach * 2.0) + 0.5).rg;
	float shore = (painted.r - 0.5) * 96.0;
	float away = length(VERTEX);
	float wide = 0.5 + 0.28 * sin(land.x * 0.041 + 1.7 * sin(land.y * 0.023)) + 0.22 * sin(land.y * 0.067 - land.x * 0.019);
	// Fine detail fades with distance before it can alias into a checkered shimmer.
	float near = 1.0 - smoothstep(14.0, 70.0, away);
	float fine = 0.5 + 0.5 * sin(land.x * 0.31 + 2.0 * sin(land.y * 0.17)) * sin(land.y * 0.27 + land.x * 0.11);
	vec3 base = mix(vec3(0.43, 0.63, 0.22), field_turf(land), near);
	vec3 color = base * mix(vec3(0.60, 0.68, 0.60), vec3(0.86, 0.86, 0.72), wide);
	color *= 1.0 + (fine - 0.5) * 0.12 * near;
	color = mix(color, vec3(0.19, 0.36, 0.20), painted.g * 0.8);

	// Water, with a pale shallow edge and a thin bank of sand.
	float wobble = sin(land.x * 0.6 + sin(land.y * 0.5) * 1.4) * 0.5 * near;
	float depth = shore + wobble;
	vec3 sand = vec3(0.62, 0.52, 0.28);
	color = mix(color, sand, 1.0 - smoothstep(0.4, 1.8, depth));
	vec3 water = mix(vec3(0.16, 0.5, 0.56), vec3(0.03, 0.2, 0.42), smoothstep(0.0, 6.0, -depth));
	float ripple = sin(land.x * 0.5 + TIME * 0.7 + sin(land.y * 0.3)) * sin(land.y * 0.8 - TIME * 0.5);
	water += vec3(0.1, 0.12, 0.12) * smoothstep(0.72, 0.95, ripple) * near;
	float is_water = 1.0 - smoothstep(-0.5, 0.5, depth);
	color = mix(color, water, is_water);

	float reach = length(land);
	float edge = reach + 0.7 * sin(atan(land.y, land.x) * 7.0) + 0.3 * sin(land.x * 2.3);
	vec3 clearing = vec3(0.86, 0.70, 0.47) * (0.94 + 0.08 * fine);
	color = mix(clearing, color, smoothstep(6.6, 7.6, edge));
	// A dark band around the clearing keeps it readable from high above.
	color *= 1.0 - 0.32 * smoothstep(6.4, 7.0, edge) * (1.0 - smoothstep(7.4, 8.6, edge));
	// The enemy's contact shadow.
	color *= 1.0 - 0.5 * (1.0 - smoothstep(0.5, 1.7, reach));

	// The far land keeps some color, so the curve of the world stands out.
	float haze = smoothstep(140.0, 900.0, away) * 0.74;
	ALBEDO = color * (1.0 - haze);
	EMISSION = mist * haze;
	ROUGHNESS = mix(0.95, 0.5, is_water);
}
