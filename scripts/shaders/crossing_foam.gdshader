shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Marks lying flat on the crossing's river, one instance each: rings spreading out from
// a splash or a float's wake, and the foam that hugs each float as it drifts.
// INSTANCE_CUSTOM: x and y depend on the kind, z is the kind (0 a ring, 1 foam), w how
// strong it is.
//   ring: x is its age, 0 to 1.
//   foam: x and y are the float's half length and half width, in world units; the
//         instance is scaled out past them by MARGIN.
uniform vec4 foam : source_color = vec4(.94, .99, 1.0, 1.0);
uniform float clock = 0.0;
const float MARGIN = .26;
varying vec4 custom;
varying vec3 world;

void vertex() {
	custom = INSTANCE_CUSTOM;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 q = (UV - .5) * 2.0;
	float alpha;
	if (custom.z < .5) {
		// A ring thinning and fading as it spreads.
		float age = custom.x;
		float r = length(q);
		float radius = mix(.2, .95, sqrt(age));
		float width = .06 + .07 * age;
		alpha = exp(-pow((r - radius) / width, 2.0)) * (1.0 - age) * (1.0 - age);
		// A fainter ring trailing inside it.
		alpha += .45 * exp(-pow((r - radius * .62) / (width * .8), 2.0)) * (1.0 - age) * (1.0 - age) * step(.15, age);
	} else {
		// Broken foam round a float, churning, thickest against its sides.
		vec2 half_size = custom.xy;
		vec2 p = q * (half_size + MARGIN);
		vec2 d = abs(p) - half_size;
		float outside = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
		float churn = noise(world.xz * 5.0 + vec2(clock * .7, -clock * .9)) * .6 + noise(world.xz * 11.0 - clock * 1.3) * .4;
		// A thin lacy band hugging the sides, broken up by the churn.
		float edge = 1.0 - smoothstep(0.0, MARGIN * (.25 + .55 * churn), outside);
		float lace = smoothstep(.5, .62, churn + edge * .3);
		alpha = edge * lace * .7;
	}
	ALBEDO = foam.rgb;
	ALPHA = clamp(alpha * custom.w, 0.0, 1.0);
}
