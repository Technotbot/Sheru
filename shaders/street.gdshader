shader_type spatial;
// Street furniture (v0.7): one vertex-coloured mesh per city chunk.
// COLOR.a picks the finish: < 0.25 = black-and-yellow painted kerb (sides
// striped, top left as the planter), 0.25-0.75 = sodium lamp head (glows at
// night), otherwise plain painted surface.
global uniform float night_factor;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
}
void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float rough = 0.85;
	if (COLOR.a < 0.25) {
		if (abs(wnrm.y) < 0.5) {
			float s = step(0.5, fract((wpos.x + wpos.z) * 0.5));
			c = mix(vec3(0.02), vec3(0.85, 0.62, 0.04), s);
		}
	} else if (COLOR.a < 0.75) {
		c = mix(vec3(0.45, 0.45, 0.42), vec3(1.0, 0.62, 0.28), night_factor);
		EMISSION = vec3(1.0, 0.62, 0.28) * night_factor * 4.0;
		rough = 0.4;
	}
	// a little grime toward the ground
	c *= mix(0.8, 1.0, clamp(wpos.y * 0.6 + 0.3, 0.0, 1.0));
	ALBEDO = c;
	ROUGHNESS = rough;
}
