// Blade color, wind and lighting shared by the battle map and the minigames.
uniform vec4 root_green : source_color = vec4(0.38, 0.55, 0.23, 1.0);
uniform vec4 tip_green : source_color = vec4(0.66, 0.80, 0.37, 1.0);
varying float blade_light;

// field is the blade's position along the ground, which carries the gusts.
vec2 grass_bend(vec2 field, vec2 facing, vec4 custom, float time, out float gust) {
	vec2 wind_dir = vec2(0.94, 0.34);
	float along = dot(field, wind_dir);
	float crosswind = dot(field, vec2(-wind_dir.y, wind_dir.x));
	float wave = 1.65 * along - time * 1.28 + sin(crosswind * 1.18);
	gust = smoothstep(-0.62, 1.0, sin(wave) + 0.30 * sin(wave * 1.73 + crosswind));
	vec2 natural_bend = facing * mix(0.15, 0.58, custom.r);
	vec2 wind = wind_dir * (0.08 + 0.51 * gust);
	wind.y += 0.06 * sin(time * 2.75 + custom.b * TAU + along);
	return natural_bend + wind;
}

vec3 blade_color(float h) {
	return mix(root_green.rgb, tip_green.rgb, smoothstep(0.02, 0.96, h)) * blade_light;
}

// Thin leaves transmit part of the light from their back face.
void light() {
	float diffuse = 0.58 + 0.42 * abs(dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * diffuse / PI;
}
