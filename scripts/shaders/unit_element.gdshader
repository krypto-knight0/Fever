shader_type spatial;
render_mode cull_disabled;

uniform sampler2D palette : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 dye : source_color;
uniform ivec3 swatches;
uniform bool enamel = false;
uniform bool spent = false;

void fragment() {
	vec3 original = texture(palette, UV).rgb;
	ivec2 cell = clamp(ivec2(UV * vec2(8.0, 4.0)), ivec2(0), ivec2(7, 3));
	int index = cell.x + cell.y * 8;
	vec3 color = original;
	if (index == swatches.x || index == swatches.y || index == swatches.z || (enamel && index == 3)) {
		// Keep the light-to-dark ramp KayKit paints down each swatch.
		float shade = mix(1.12, 0.60, fract(UV.y * 4.0));
		vec3 fabric = dye.rgb * shade;
		if (index == swatches.y) fabric *= 0.75;
		color = mix(original, fabric, index == swatches.z ? 0.50 : 0.94);
	}
	ALBEDO = spent ? vec3(0.035 + 0.63 * dot(color, vec3(0.2126, 0.7152, 0.0722))) : color;
	ROUGHNESS = spent ? 1.0 : 0.5;
}
