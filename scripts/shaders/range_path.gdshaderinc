// The worn path out to the enemy's clearing in the archery and infantry games,
// shared by the ground that paints it and the grass that keeps off it.
// Needs stage_turf.gdshaderinc first.
// Where the path ends, as stage x and z, and how wide its clearing is.
uniform vec2 target = vec2(0.0, -30.0);
uniform float clearing = 2.4;
// Where the worn path starts, nearest the viewer.
uniform float path_end = 1.5;
// The stage's own origin, so the pattern uses the same x and z as the rules.
uniform vec2 origin = vec2(0.0);

// The path leaves from in front of the viewer, at x = 0, and runs straight out to
// the enemy wherever it stands, with a gentle wander.
float path_x(float z) {
	return target.x * clamp(z / min(target.y, -1.0), 0.0, 1.0) + 0.22 * sin(z * 0.23 + 1.3) * smoothstep(-0.5, -6.0, z) + 0.12 * sin(z * 0.61);
}

// Its edge is ragged where grass creeps in. `detail` smooths it out far off.
float path_ragged(vec2 p, float detail) {
	return (turf_noise(p * vec2(2.4, 1.6)) - 0.5) * 0.34 * detail;
}

float path_half_width(vec2 p, float ragged) {
	return 0.78 + 0.08 * sin(p.y * 1.7) + 0.05 * sin(p.y * 4.3 + p.x) + ragged;
}

// 1 along the stretch the path runs, from the viewer to the clearing.
float path_stretch(vec2 p) {
	return step(target.y - clearing * 0.6, p.y) * step(p.y, path_end);
}

// Measured out from the clearing's middle, scaled so its edge is at `clearing`.
float clearing_edge(vec2 p, float ragged) {
	float ring = length((p - target) / vec2(1.0, 0.8));
	return ring + 0.18 * sin(atan(p.y - target.y, p.x - target.x) * 6.0) + 0.06 * sin(p.x * 3.1) + ragged;
}
