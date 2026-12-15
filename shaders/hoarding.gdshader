shader_type spatial;
// Rooftop hoarding: a made-up ad per board (fictional brands only), painted
// from INSTANCE_CUSTOM.x seed: colour field, product blob, headline bars,
// a slogan strip. Floodlit at night.
render_mode cull_back;
global uniform float night_factor;
varying float seed;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
void vertex() { seed = INSTANCE_CUSTOM.x; }

void fragment() {
	vec2 uv = UV;
	vec3 bg = vec3(hash(vec2(seed, 1.0)), hash(vec2(seed, 2.0)), hash(vec2(seed, 3.0)));
	bg = mix(bg, vec3(0.95, 0.75, 0.1), step(0.7, hash(vec2(seed, 4.0))));
	vec3 bg2 = bg * 0.6 + vec3(0.1);
	vec3 col = mix(bg, bg2, uv.y);
	// product / face circle
	vec2 c = vec2(mix(0.22, 0.78, step(0.5, hash(vec2(seed, 5.0)))), 0.5);
	float r = length((uv - c) * vec2(2.4, 1.0));
	vec3 pc = vec3(hash(vec2(seed, 6.0)), hash(vec2(seed, 7.0)), 0.9);
	col = mix(col, pc, step(r, 0.32));
	col = mix(col, vec3(1.0), step(abs(r - 0.33), 0.012));
	// headline bars (on the other side from the circle)
	float tx = c.x < 0.5 ? 0.48 : 0.06;
	for (int i = 0; i < 3; i++) {
		float y0 = 0.2 + float(i) * 0.2;
		float w = 0.4 - float(i) * 0.08 * hash(vec2(seed, float(i)));
		float bar = step(tx, uv.x) * step(uv.x, tx + w) * step(y0, uv.y) * step(uv.y, y0 + (i == 0 ? 0.12 : 0.07));
		col = mix(col, i == 0 ? vec3(1.0) : vec3(0.05), bar);
	}
	// slogan strip and frame edge
	col = mix(col, vec3(0.9, 0.1, 0.1) * step(0.5, hash(vec2(seed, 9.0))) + vec3(0.05), step(0.88, uv.y));
	float edge = 1.0 - step(0.015, uv.x) * step(uv.x, 0.985) * step(0.03, uv.y) * step(uv.y, 0.97);
	col = mix(col, vec3(0.15), edge);
	ALBEDO = col;
	ROUGHNESS = 0.7;
	// floodlights from below: brighter at the bottom
	EMISSION = col * night_factor * mix(0.9, 0.35, uv.y);
}
