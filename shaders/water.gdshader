shader_type spatial;
render_mode cull_disabled;
uniform vec3 deep = vec3(0.07, 0.25, 0.33);
uniform vec3 shallow = vec3(0.18, 0.42, 0.45);
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(w.x * 0.05 + TIME * 0.8) * 0.15 + cos(w.z * 0.04 + TIME * 0.6) * 0.15;
}
void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n = sin(w.x * 0.3 + TIME) * cos(w.z * 0.27 - TIME * 0.7);
	ALBEDO = mix(deep, shallow, 0.5 + 0.25 * n);
	ROUGHNESS = 0.12;
	METALLIC = 0.1;
	SPECULAR = 0.6;
}
