shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// Drawn with the solid things, so the blur shaders have it to mix in along the
// skyline. (Turning depth_draw off would move it after them.)
// The sky behind the outdoor minigames, drawn across the whole screen. Scenes with
// a painted horizon use it as a backdrop. A camera that really turns looks around
// the whole dome instead. Colors are uniforms so each scene keeps its time of day.
// Red is how lit a cloud is, green its bright rim, and blue how far off it is.
uniform sampler2D cloud_map : filter_linear, repeat_enable;
uniform vec3 zenith : source_color = vec3(0.2, 0.55, 0.9);
uniform vec3 horizon : source_color = vec3(0.72, 0.9, 0.96);
uniform vec3 cloud_light : source_color = vec3(1.0);
uniform vec3 cloud_shadow : source_color = vec3(0.62, 0.74, 0.92);
uniform vec3 sun_core : source_color = vec3(1.0, 0.99, 0.88);
uniform vec3 sun_glow : source_color = vec3(1.0, 0.9, 0.62);
uniform bool dome = false;
// As a share of the screen's height, from the top.
uniform float horizon_y = 0.34;
uniform vec2 sun_at = vec2(0.76, 0.22);
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform float drift = 0.0;
// For a dome seen from high up: how much of the painted cloud bank along the
// picture's bottom to clear, so open sky runs down to the land.
uniform float clear_horizon = 0.0;
// A thin band of the land's haze along the horizon, as a share of the dome's height.
uniform vec3 horizon_haze : source_color = vec3(0.75, 0.88, 0.95);
uniform float haze_band = 0.0;

varying vec3 ray;

// How much of the screen the picture fills, and how often it goes round a dome.
const float SCREEN_WIDE = 0.517;
const float SCREEN_TALL = 0.42;
const float ROUND = 3.0;

void vertex() {
	// Just short of the far plane, where a scene with fog would paint it over. This
	// renderer's depth runs from near at 1 to far at -1.
	POSITION = vec4(VERTEX.xy, -0.999999, 1.0);
	vec4 view = INV_PROJECTION_MATRIX * vec4(VERTEX.xy, 1.0, 1.0);
	ray = mat3(INV_VIEW_MATRIX) * (view.xyz / view.w);
}

void fragment() {
	float height;
	vec2 map;
	float sun;
	if (dome) {
		vec3 d = normalize(ray);
		height = d.y;
		float rise = asin(clamp(d.y, -1.0, 1.0)) / (PI * 0.5);
		// Spread the picture's lower part over the first forty degrees of sky.
		map = vec2(atan(d.x, -d.z) / (2.0 * PI) * ROUND, 1.0 - rise * 1.9);
		sun = distance(d, normalize(sun_direction)) * 2.4;
	} else {
		float up = horizon_y - SCREEN_UV.y;
		height = up / horizon_y * 0.7;
		map = vec2(SCREEN_UV.x * SCREEN_WIDE, 1.0 - up / SCREEN_TALL);
		sun = length((SCREEN_UV - sun_at) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0)) * 5.0;
	}
	float climb = pow(clamp(height, 0.0, 1.0), 0.62);
	vec3 color = mix(horizon, zenith, climb);
	// A soft bloom around a clean disc, as anime skies paint the sun.
	color += sun_glow * (0.5 * exp(-sun * 3.4) + 0.14 * exp(-sun * 0.95));
	if (haze_band > 0.0) {
		// Mostly under the level line, where a high camera sees the land curve away.
		float band = 1.0 - smoothstep(-haze_band, haze_band * 0.3, height);
		color = mix(color, horizon_haze, band * 0.8);
	}
	color = mix(color, sun_core, 1.0 - smoothstep(0.13, 0.155, sun));
	if (map.y < 1.0 && map.y > 0.0) {
		vec4 cloud = texture(cloud_map, vec2(map.x + drift, map.y));
		// Sunlight bleeds through the edge of whatever passes in front of the sun.
		vec3 tone = mix(cloud_shadow, cloud_light, cloud.r);
		float near_sun = exp(-sun * 0.95);
		tone += (cloud_light * 0.1 + sun_glow * 0.45 * near_sun) * cloud.g + sun_glow * 0.12 * near_sun;
		tone = mix(tone, horizon, cloud.b * 0.7);
		float bank = dome ? smoothstep(0.78, 0.92, map.y) * clear_horizon : 0.0;
		color = mix(color, tone, cloud.a * (1.0 - bank) * (1.0 - smoothstep(0.93, 1.0, map.y)));
	}
	ALBEDO = color;
}
