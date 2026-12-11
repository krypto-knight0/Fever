shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// A shield made of an element's light: a domed body with the element moving in it and a
// hot rim. It can carry an arrow for the way to cut it, and an outline that closes on
// the rim as its beat comes. A cut one is drawn twice, half each, with the cut's edge glowing.
uniform vec4 hot : source_color = vec4(1.0);
uniform vec4 tint : source_color = vec4(0.2, 1.0, 0.4, 1.0);
uniform vec4 dark : source_color = vec4(0.0, 0.3, 0.1, 1.0);
// 0 fire, 1 water, 2 thunder, 3 none.
uniform int element = 2;
// The way its flat top faces, with y up. The arrow points the other way, so a cut starts
// at the top and ends at the shield's foot: an upright shield is cut downward.
uniform vec2 way = vec2(0.0, 1.0);
uniform bool marked = true;
uniform float clock = 0.0;
// How far off its beat is: 1 as the outline appears, 0 on the beat.
uniform float ring = 1.0;
// The half to keep, as the cut's normal. Zero keeps it whole.
uniform vec2 keep = vec2(0.0);
uniform float fade = 1.0;
// 0 a heater shield, 1 a heart.
uniform int shape = 0;
global uniform float bloom;
varying vec2 p;

// The square reaches this far past the shield, for its glow and the outline.
const float REACH = 1.6;

void vertex() {
	p = (UV - 0.5) * vec2(2.0, -2.0) * REACH;
	VERTEX.z += 0.17 * (1.0 - 0.6 * min(dot(p, p), 1.6));
}

// Below zero inside a heater shield about one unit in half height.
float shield(vec2 q) {
	float down = clamp((0.15 - q.y) / 1.12, 0.0, 1.0);
	float half_width = 0.8 * sqrt(max(0.0, 1.0 - down * down * (0.6 + 0.4 * down)));
	float side = (abs(q.x) - half_width) * mix(1.0, 0.72, down);
	float top = q.y - (0.74 + 0.2 * q.x * q.x);
	return max(max(side, top), -q.y - 0.98);
}

// Below zero inside a heart about as tall, its point at the shield's foot.
float heart(vec2 q) {
	vec2 h = vec2(abs(q.x), q.y + 0.95) / 1.5;
	float d;
	if (h.x + h.y > 1.0) {
		d = length(h - vec2(0.25, 0.75)) - 0.35355;
	} else {
		vec2 a = h - vec2(0.0, 1.0);
		vec2 b = h - 0.5 * max(h.x + h.y, 0.0);
		d = sqrt(min(dot(a, a), dot(b, b))) * sign(h.x - h.y);
	}
	return d * 1.5;
}

float outline_of(vec2 q) {
	return shape == 1 ? heart(q) : shield(q);
}

float arrow(vec2 q) {
	vec2 a = vec2(-dot(q, way), dot(q, vec2(-way.y, way.x)));
	float shaft = max(abs(a.x + 0.17) - 0.29, abs(a.y) - 0.105);
	float head = max(-0.02 - a.x, (a.x + abs(a.y) - 0.48) * 0.707);
	return min(shaft, head);
}

// The element at work inside, from 0 to 1.
float stir(vec2 q) {
	if (element == 0) {
		float lick = sin(q.x * 7.0 + 1.6 * sin(q.y * 4.0 - clock * 6.0)) * sin(q.y * 5.0 - clock * 8.0 + q.x * 2.0);
		return smoothstep(-0.1, 0.9, lick - q.y * 0.5);
	}
	if (element == 1) {
		float wave = sin(q.x * 6.0 + clock * 2.2 + 2.0 * sin(q.y * 3.0 + clock * 1.3));
		return pow(1.0 - abs(wave), 2.0);
	}
	if (element == 2) {
		float tick = floor(clock * 14.0);
		float zag = 0.28 * sin(q.y * 9.0 + tick * 2.4) + 0.16 * sin(q.y * 21.0 - tick * 4.1);
		return max(0.03 / (abs(q.x - zag) + 0.03), 0.02 / (abs(q.x + zag * 1.4) + 0.03));
	}
	return 0.5 + 0.5 * sin(length(q) * 9.0 - clock * 5.0);
}

// Turned so the top faces along `way`.
vec2 turned(vec2 q) {
	return vec2(dot(q, vec2(way.y, -way.x)), dot(q, way));
}

void fragment() {
	vec2 q = turned(p);
	float d = outline_of(q);
	float soft = fwidth(p.x) * 1.2;
	float inside = 1.0 - smoothstep(-soft, soft, d);
	float rim = exp(-pow((d + 0.065) / 0.055, 2.0));
	float halo = exp(-max(d, 0.0) * 5.5) * (1.0 - inside);

	// The body is clear enough to see through, and deepest in the middle.
	float power = stir(p);
	vec3 color = mix(dark.rgb, tint.rgb, 0.22 + 0.5 * power + 0.25 * smoothstep(-0.5, 0.0, d));
	float alpha = inside * (0.66 + 0.16 * power);
	color = mix(color, tint.rgb * tint.rgb * (1.0 + 1.1 * bloom), halo);
	alpha = max(alpha, halo * 0.5);
	// The harder it burns, the purer its color, or its glow would wash out to white.
	vec3 pure = pow(tint.rgb, vec3(1.0 + 0.45 * bloom));
	vec3 rim_color = mix(pure, hot.rgb, 0.14) * (1.0 + 1.5 * bloom);
	color = mix(color, rim_color, rim);
	alpha = max(alpha, rim);

	// A dark edge keeps the arrow clear of whatever is behind it.
	float a = marked ? arrow(p) : 9.0;
	color = mix(color, dark.rgb * 0.45, (1.0 - smoothstep(0.0, 0.09, a)) * 0.85 * inside);
	float mark = 1.0 - smoothstep(-soft, soft, a);
	color = mix(color, vec3(1.0) + 0.35 * bloom * hot.rgb, mark);
	alpha = max(alpha, mark * inside);

	float near = 1.0 - ring;
	float outline = exp(-pow(outline_of(q / (1.0 + 0.52 * ring)) / 0.028, 2.0)) * smoothstep(0.0, 0.25, near) * step(0.001, ring);
	color = mix(color, hot.rgb * (1.0 + 0.6 * bloom), outline * (1.0 - mark));
	alpha = max(alpha, outline * 0.9);

	if (dot(keep, keep) > 0.0) {
		float off = dot(p, keep);
		if (off < 0.0) {
			discard;
		}
		float edge = exp(-off * 16.0) * inside;
		color = mix(color, hot.rgb * (1.0 + 2.0 * bloom), edge);
		alpha = max(alpha, edge);
	}
	ALBEDO = color;
	ALPHA = clamp(alpha * fade, 0.0, 1.0);
}
