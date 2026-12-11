shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled;
#include "res://scripts/shaders/map_daylight.gdshaderinc"
#include "res://scripts/shaders/grass_blade.gdshaderinc"
#include "res://scripts/shaders/stage_turf.gdshaderinc"
#include "res://scripts/shaders/range_path.gdshaderinc"

// Distant bluffs in the flight minigame recede into the mist.
uniform vec3 haze_color : source_color;
uniform float haze = 0.0;
uniform bool animated = true;
// Level of detail in the minigames, by distance from the eye. Between thin_near and
// thin_far the field thins to keep_far of its blades, by each blade's rank (custom
// alpha), and those left widen to keep the cover. Between fade_near and fade_far the
// rest sink into the ground, so the field ends before its patches do. The battle map
// leaves these out of reach.
uniform float thin_near = 1e6;
uniform float thin_far = 2e6;
uniform float keep_far = 1.0;
uniform float fade_near = 1e6;
uniform float fade_far = 2e6;
// How much rank a blade takes to shrink away once the field passes it.
const float RANK_SPAN = 0.12;
// In the archery and infantry games no blade grows on the worn path or in the
// clearing: the same path the ground paints, ragged edge and all.
uniform bool keep_off_path = false;

float on_path(vec3 root) {
	if (!keep_off_path) { return 0.0; }
	vec2 p = root.xz - origin;
	float ragged = path_ragged(p, 1.0);
	float off = abs(p.x - path_x(p.y)) - path_half_width(p, ragged);
	float trail = path_stretch(p) * (1.0 - step(0.06, off));
	return max(trail, 1.0 - step(clearing + 0.08, clearing_edge(p, ragged)));
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float h = UV.y;
	float length_y = length(MODEL_MATRIX[1].xyz);
	vec2 facing = normalize(MODEL_MATRIX[2].xz);
	float away = distance(root, CAMERA_POSITION_WORLD);
	float keep = mix(1.0, keep_far, smoothstep(thin_near, thin_far, away));
	float stays = (1.0 - smoothstep(keep, keep + RANK_SPAN, INSTANCE_CUSTOM.a)) * (1.0 - on_path(root));
	float grow = 1.0 - smoothstep(fade_near, fade_far, away);
	float tall = stays * grow;
	float wide = stays * min(inversesqrt(keep), 2.0) * mix(0.6, 1.0, grow);
	vec3 across_dir = normalize(MODEL_MATRIX[0].xyz);
	vec3 off = VERTEX - root;
	float across = dot(off, across_dir);
	VERTEX = root + (off - across_dir * across) * tall + across_dir * across * wide;
	length_y *= tall;
	float gust;
	vec2 bend = grass_bend(root.xz, facing, INSTANCE_CUSTOM, animated ? TIME : 0.0, gust);
	VERTEX.xz += length_y * h * h * bend;
	VERTEX.y -= length_y * h * h * 0.19 * dot(bend, bend);
	NORMAL = normalize(vec3(facing.x, 0.90 + 1.7 * h * length(bend), facing.y));
	field_position = root.xz;
	blade_light = 0.88 + 0.14 * INSTANCE_CUSTOM.g + 0.11 * gust * h;
	if (field_lighting) {
		// Keep the tall silhouette in the orthographic view, but store blade
		// depth in a thin layer below contact shadows and range markings.
		vec3 toward_camera = INV_VIEW_MATRIX[2].xyz;
		VERTEX -= toward_camera * (0.925 * VERTEX.y / toward_camera.y);
	}
}

void fragment() {
	ALBEDO = mix(field_light(blade_color(UV.y)), haze_color, haze);
	ROUGHNESS = 1.0;
}
