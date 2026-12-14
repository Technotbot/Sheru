shader_type spatial;
// Sodium lamp head: dark by day, glowing orange at night.
global uniform float night_factor;
uniform vec3 lamp : source_color = vec3(1.0, 0.62, 0.28);
void fragment() {
	ALBEDO = mix(vec3(0.55, 0.55, 0.5), lamp, night_factor);
	EMISSION = lamp * night_factor * 4.0;
	ROUGHNESS = 0.4;
}
