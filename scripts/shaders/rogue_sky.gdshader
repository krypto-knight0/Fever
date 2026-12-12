shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// Rogue mode's sky, across the whole screen behind the land: deep blue overhead, high thin
// streaks, and heaped clouds that get smaller and paler towards the horizon. Red in the
// picture is how lit a cloud is, green its bright rim, and blue how far off it is. The
// colors are each map's own (overworld.gd), and `turn` moves to the next map's clouds.
uniform sampler2D cloud_map : filter_linear, repeat_enable;
uniform vec3 zenith : source_color;
uniform vec3 middle : source_color;
uniform vec3 horizon : source_color;
uniform vec3 cloud_light : source_color;
uniform vec3 cloud_shadow : source_color;
uniform vec3 sun_glow : source_color;
// How far down the screen the sky reaches, and the sun, as shares of it.
uniform float horizon_y = 0.36;
uniform vec2 sun_at = vec2(0.77, 0.15);
// Which parts of the picture this map and the next one see, and how far it is between them.
uniform vec2 part = vec2(0.0);
uniform float turn = 0.0;

const float PICTURE_SHAPE = 864.0 / 2048.0;

void vertex() {
	// Just short of the far plane. This renderer's depth runs from near at 1 to far at -1.
	POSITION = vec4(VERTEX.xy, -0.999999, 1.0);
}

float grain(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(c, vec2(12.99, 78.23)), dot(c + vec2(1.0, 0.0), vec2(12.99, 78.23)), dot(c + vec2(0.0, 1.0), vec2(12.99, 78.23)), dot(c + vec2(1.0), vec2(12.99, 78.23)))) * 4375.85);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

// Ice clouds, combed out along the wind.
float streaks(vec2 p) {
	p = mat2(vec2(0.96, 0.28), vec2(-0.28, 0.96)) * p;
	p.y += 0.16 * grain(p * vec2(1.3, 2.0));
	float fine = grain(p * vec2(2.2, 15.0)) * 0.5 + grain(p * vec2(4.5, 34.0)) * 0.3 + grain(p * vec2(9.0, 70.0)) * 0.2;
	return smoothstep(0.42, 0.85, fine) * smoothstep(0.42, 0.8, grain(p * vec2(1.1, 2.6) + 7.3));
}

void fragment() {
	float aspect = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	// 1 at the top of the screen, 0 where the sky meets the land.
	float up = 1.0 - SCREEN_UV.y / horizon_y;
	vec3 color = mix(horizon, middle, smoothstep(0.02, 0.45, up));
	color = mix(color, zenith, smoothstep(0.32, 1.0, up));
	vec2 from_sun = (SCREEN_UV - sun_at) * vec2(aspect, 1.0);
	float sun = length(from_sun) * 5.0;
	float halo = exp(-sun * 3.4);
	float wide = exp(-sun * 0.85);
	if (up > 0.0) {
		float high = streaks(vec2(SCREEN_UV.x * aspect, SCREEN_UV.y) * 5.0 + (turn < 0.5 ? part.x : part.y) * 9.0);
		high *= smoothstep(0.2, 0.55, up) * abs(1.0 - 2.0 * turn);
		color = mix(color, cloud_light, high * 0.5);
	}
	color += sun_glow * (0.6 * halo + 0.16 * wide);
	color = mix(color, vec3(1.0, 0.995, 0.95), 1.0 - smoothstep(0.1, 0.13, sun));
	if (up > 0.0 && up < 1.0) {
		vec2 at = vec2(SCREEN_UV.x * aspect / horizon_y * PICTURE_SHAPE, 1.0 - up);
		vec4 cloud = texture(cloud_map, at + vec2(part.x, 0.0));
		if (turn > 0.0) cloud = mix(cloud, texture(cloud_map, at + vec2(part.y, 0.0)), turn);
		vec3 tone = mix(cloud_shadow, cloud_light, cloud.r);
		// Light comes through the thin edges, most of all near the sun.
		tone += (cloud_light * 0.1 + sun_glow * 0.5 * wide) * cloud.g;
		tone += sun_glow * 0.12 * wide;
		tone = mix(tone, mix(horizon, middle, 0.3), cloud.b * 0.75);
		color = mix(color, tone, cloud.a * smoothstep(0.0, 0.12, up));
	}
	ALBEDO = color;
}
