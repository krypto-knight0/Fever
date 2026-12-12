shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;
#include "res://scripts/shaders/planet.gdshaderinc"

// A painted cloud to fly past: a card that always faces the camera and stays level. Its
// edges are cut out rather than blended, so that the blur shaders see it with the land.
// It thins out as the camera nears it, instead of filling the screen.
uniform sampler2D cards : filter_linear_mipmap;
uniform vec3 light : source_color = vec3(1.0);
uniform vec3 shadow : source_color = vec3(0.62, 0.74, 0.92);
uniform vec3 mist : source_color;
uniform float drift = 0.0;
// Whether the land drops away with distance, as on a small planet.
uniform bool curved = false;
uniform float haze_near = 120.0;
uniform float haze_far = 700.0;
varying flat vec2 card;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz + vec3(drift, 0.0, 0.0);
	if (curved) at.y -= planet_drop(at.xz);
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 0.0);
	vec3 toward = normalize(CAMERA_POSITION_WORLD - at);
	vec3 across = normalize(cross(vec3(0.0, 1.0, 0.0), toward));
	vec3 up = cross(toward, across);
	// The way it was turned picks its picture.
	float pick = floor(fract(atan(MODEL_MATRIX[0].z, MODEL_MATRIX[0].x) / (2.0 * PI) + 1.0) * 7.99);
	card = vec2(mod(pick, 4.0), floor(pick / 4.0));
	vec3 world = at + across * VERTEX.x * size.x + up * VERTEX.y * size.y;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec4 cloud = texture(cards, (card + UV) * vec2(0.25, 0.5));
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float far = length(VERTEX);
	if (cloud.a * smoothstep(5.0, 18.0, far) < mix(0.2, 0.8, dither)) discard;
	vec3 tone = mix(shadow, light, cloud.r) + light * 0.1 * cloud.g;
	ALBEDO = mix(tone, mist, smoothstep(haze_near, haze_far, far) * 0.65);
}
