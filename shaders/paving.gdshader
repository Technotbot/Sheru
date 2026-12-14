shader_type spatial;
// World-space paving for promenades, footpaths and open ground: tile joints,
// weathered stains and grime, darker and glossy when the street is wet.
render_mode cull_back;

global uniform float wetness;
uniform vec3 base_color : source_color = vec3(0.5, 0.48, 0.44);
uniform vec3 joint_color : source_color = vec3(0.3, 0.29, 0.27);
uniform vec2 tile = vec2(0.6, 0.6);
uniform float joint = 0.025;
uniform float grime = 0.35;
uniform float stain_scale = 0.09;
varying vec3 wpos;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 g = p / tile;
	vec2 id = floor(g);
	// running bond: every other row shifted half a tile
	g.x += mod(id.y, 2.0) * 0.5;
	id = floor(g);
	vec2 f = fract(g);
	float j = 1.0 - step(joint / tile.x, f.x) * step(f.x, 1.0 - joint / tile.x) * step(joint / tile.y, f.y) * step(f.y, 1.0 - joint / tile.y);
	float tv = hash(mod(id, 251.0)) * 0.12 - 0.06;
	float st = vnoise(p * stain_scale) * 0.6 + vnoise(p * stain_scale * 4.3) * 0.4;
	vec3 col = base_color * (1.0 + tv) * mix(1.0, 0.72, smoothstep(0.45, 0.85, st) * grime);
	col = mix(col, joint_color, j);
	// wet: darker, glossy, puddles collect in low stains
	float puddle = smoothstep(0.55, 0.7, st) * wetness;
	col *= 1.0 - wetness * 0.38;
	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.35, wetness) * (1.0 - puddle * 0.85);
	SPECULAR = 0.4 + wetness * 0.2;
}
