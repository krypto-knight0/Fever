shader_type spatial;
render_mode unshaded, world_vertex_coords, shadows_disabled;

// The spiral dive's lit cloud volumes, for a camera on the ground.
uniform vec3 light : source_color = vec3(1.0);
uniform vec3 shadow : source_color = vec3(0.62, 0.74, 0.92);
uniform vec3 mist : source_color;
uniform vec3 sun_direction = vec3(-0.4, 0.4, -0.8);
uniform float drift = 0.0;
varying vec3 facing;
varying vec3 world;

void vertex() {
	VERTEX.x += drift;
	facing = NORMAL;
	world = VERTEX;
}

void fragment() {
	vec3 n = normalize(facing);
	float lit = 0.55 * dot(n, normalize(sun_direction)) + 0.65 * n.y;
	vec3 color = mix(shadow, light, smoothstep(-0.32, 0.24, lit));
	float edge = 1.0 - clamp(dot(n, normalize(CAMERA_POSITION_WORLD - world)), 0.0, 1.0);
	color = mix(color, shadow, edge * edge * 0.55);
	float haze = smoothstep(120.0, 700.0, distance(world, CAMERA_POSITION_WORLD)) * 0.6;
	ALBEDO = mix(color, mist, haze);
}
