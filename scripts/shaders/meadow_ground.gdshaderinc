// The foreshortened ground of the clearing. x is centered and y runs from the
// horizon at 0 to the bottom of the stage at 1.
uniform float clearing_y;

float meadow_scale(float y) {
	return 0.8 + 2.6 * y;
}

// Below one is sand, above one is turf.
float meadow_edge(float x, float y) {
	float path = abs(x + .034*sin(8.0*y)) / (.078 + .38*y);
	float clearing = length(vec2(x, (y-clearing_y)*2.95)) / (.22+.67*clearing_y);
	return min(clearing, path) + .022*sin(51.*x+12.*y) + .015*cos(85.*y);
}

// Undo the foreshortening, so clouds cross the clearing as they do the map.
vec2 meadow_field(float x, float y) {
	float s = meadow_scale(y);
	return vec2(3.0 + x * 7.5 / s, log(s / 0.8) / 0.26);
}
