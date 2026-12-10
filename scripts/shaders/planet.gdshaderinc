// Bends the world down with distance from the flier, as on a small planet. The
// land nearby stays flat, so rings, the enemy and the flier need no bending.
uniform vec2 planet_eye;
const float PLANET_RADIUS = 1150.0;
const float PLANET_FLAT = 60.0;

float planet_drop(vec2 world_xz) {
	float reach = max(0.0, distance(world_xz, planet_eye) - PLANET_FLAT);
	return reach * reach / (2.0 * PLANET_RADIUS);
}
