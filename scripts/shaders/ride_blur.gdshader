shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

// The rides' screen blur, and the one on the way to a Rogue run's next map: the land smears along its own motion, worked out for each
// pixel from its depth, and the distance softens as in distance_blur. It does both in
// one pass, since a second one couldn't see the first one's picture. The rider
// moves with the camera, so they stay sharp, and don't smear over the land.
uniform sampler2D scene_color : hint_screen_texture, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest;
uniform float near_distance = 16.0;
uniform float far_distance = 46.0;
// The distance blur's radius, as a share of the screen's height, or 0 for none.
uniform float reach = .0024;
// How far the land moves past the camera while the shutter is open.
uniform vec3 motion = vec3(0.0);
// A box around the rider: the middle of its floor, and its half width, height and
// half length.
uniform vec3 rider = vec3(0.0);
uniform vec3 rider_size = vec3(0.95, 3.4, 1.75);
// And where it is on the screen, as left, top, right and bottom.
uniform vec4 rider_rect = vec4(0.0, 0.0, 1.0, 1.0);

const int TAPS = 8;
// The longest smear, as a share of the screen's height.
const float LONGEST = 0.075;
const vec2 DISC[8] = vec2[8](vec2(1.0, 0.0), vec2(-.7, .7), vec2(0.0, -1.0), vec2(.7, .7),
	vec2(-1.0, 0.0), vec2(.7, -.7), vec2(0.0, 1.0), vec2(-.7, -.7));

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec3 place_at(vec2 uv, float depth, mat4 unproject) {
	vec4 view = unproject * vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
	return view.xyz / view.w;
}

bool on_rider(vec3 world, vec3 foot, vec3 size) {
	vec3 from = world - foot;
	return from.y > 0.07 && from.y < size.y && abs(from.x) < size.x && abs(from.z) < size.z;
}

void fragment() {
	vec3 color = texture(scene_color, SCREEN_UV).rgb;
	float depth = texture(scene_depth, SCREEN_UV).x;
	if (depth > 0.0) {
		vec3 view = place_at(SCREEN_UV, depth, INV_PROJECTION_MATRIX);
		bool sharp = on_rider((INV_VIEW_MATRIX * vec4(view, 1.0)).xyz, rider, rider_size);
		float away = smoothstep(near_distance, far_distance, -view.z) * reach;
		// Where this spot of land was when the shutter opened.
		vec3 before = view - mat3(VIEW_MATRIX) * motion;
		before.z = min(before.z, -0.2);
		vec4 clip = PROJECTION_MATRIX * vec4(before, 1.0);
		vec2 smear = SCREEN_UV - (clip.xy / clip.w * 0.5 + 0.5);
		vec2 tall = vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		float span = length(smear * tall);
		smear *= min(1.0, LONGEST / max(span, 0.00001));
		float pixel = 1.0 / VIEWPORT_SIZE.y;
		if (!sharp && (span > pixel || away > pixel * 0.1)) {
			// A different start for each pixel turns the steps between taps into grain.
			float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
			vec2 low = min(SCREEN_UV - smear, SCREEN_UV + smear);
			vec2 high = max(SCREEN_UV - smear, SCREEN_UV + smear);
			bool near_rider = high.x > rider_rect.x && low.x < rider_rect.z && high.y > rider_rect.y && low.y < rider_rect.w;
			vec3 total = color;
			float count = 1.0;
			for (int i = 0; i < TAPS; i++) {
				float along = (float(i) + 0.5 + jitter * 0.8) / float(TAPS) - 0.5;
				vec2 uv = clamp(SCREEN_UV + smear * along + DISC[i] * away / tall, vec2(0.0), vec2(1.0));
				if (near_rider) {
					vec3 spot = place_at(uv, texture(scene_depth, uv).x, INV_PROJECTION_MATRIX);
					if (on_rider((INV_VIEW_MATRIX * vec4(spot, 1.0)).xyz, rider, rider_size)) {
						continue;
					}
				}
				total += texture(scene_color, uv).rgb;
				count += 1.0;
			}
			color = total / count;
		}
	}
	ALBEDO = color;
}
