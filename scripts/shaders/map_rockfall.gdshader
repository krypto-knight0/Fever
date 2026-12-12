shader_type spatial;
render_mode unshaded, cull_disabled;

// On a battle map the cliffs shed a few rocks over and over. On a Rogue map a tile kicks up
// only their dust, once, as it rises or sinks: `burst` is then how many seconds in it is,
// counting from when the rocks would have begun to fall.
uniform float burst = -1.0;
uniform float grain = 1.0;

varying flat float piece;
varying float opacity;

void vertex() {
	float seed = INSTANCE_CUSTOM.b;
	float id = round(INSTANCE_CUSTOM.a * 32.0);
	piece = mod(id, 6.0);
	float site = floor(id / 6.0);
	float interval = 2.55 + 0.85 * seed;
	float clock = TIME + seed * 31.0;
	float beat = floor(clock / interval);
	float cycle = floor(beat / 3.0);
	// Rotate the starting ledge each cycle so the eye can't follow a
	// repeating left-to-right sweep. Each group still lands together.
	float active_site = mod(beat + cycle + floor(seed * 3.0), 3.0);
	float t = mod(clock, interval) - 0.32 * fract(beat * 0.618 + seed);
	if (site != active_site) { t = -1.0; }
	if (burst >= 0.0) { t = burst - 0.34 * fract(seed * 7.3); }
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 drop = vec3(0.0, -INSTANCE_CUSTOM.g, INSTANCE_CUSTOM.r);
	float size;
	float spin = 0.0;
	if (piece < 2.0) {
		float start = piece * 0.14;
		float u = clamp((t - start) / 0.49, 0.0, 1.0);
		origin += vec3(((seed - 0.5) * 0.09 * u + piece * 0.035) * grain, drop.y * u * u,
			drop.z * u + 0.042 * grain * sin(3.14159 * u));
		size = 0.063 - piece * 0.014;
		spin = 5.2 * u + seed * 6.0;
		opacity = smoothstep(start, start + 0.06, t) * (1.0 - smoothstep(0.46, 0.52, t - start));
	} else {
		float i = piece - 2.0;
		float u = clamp((t - 0.46 - i * 0.065) / 0.82, 0.0, 1.0);
		origin += drop;
		origin.x += grain * ((seed - 0.5) * 0.09 + (i - 1.5) * (0.018 + u * 0.047));
		origin.y += grain * (0.018 + (0.10 + 0.035 * sin(i + seed)) * u);
		origin.z += grain * (0.025 + u * 0.06);
		size = 0.053 + 0.17 * u;
		opacity = 0.70 * smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.30, 1.0, u));
	}
	vec2 corner = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * VERTEX.xy;
	vec4 view = VIEW_MATRIX * vec4(origin, 1.0);
	view.xy += corner * size * grain * step(0.001, opacity);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	if (piece < 2.0) {
		float chip = max(abs(p.y + p.x * 0.22), abs(p.x) * 0.85 + abs(p.y) * 0.45);
		ALBEDO = mix(vec3(0.30, 0.33, 0.34), vec3(0.65, 0.67, 0.60), step(p.y, p.x * 0.4));
		ALPHA = opacity * (1.0 - smoothstep(0.67, 0.94, chip));
	} else {
		ALBEDO = vec3(0.86, 0.81, 0.65);
		ALPHA = opacity * (1.0 - smoothstep(0.40, 1.0, length(p)));
	}
}
