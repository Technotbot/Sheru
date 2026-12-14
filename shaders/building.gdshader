shader_type spatial;
// Cheap procedural facade for MultiMesh buildings.
// INSTANCE_CUSTOM.xyz = building size in metres; instance color = wall tint.
render_mode cull_back;

global uniform float night_factor;
varying vec3 local_pos;
varying vec3 size;
varying vec3 obj_normal;
varying vec4 tint;

// sin-free hash: stable on mobile GPUs with mediump floats (sin-based hashes
// turn into per-pixel static there)
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	size = INSTANCE_CUSTOM.xyz;
	local_pos = VERTEX * size;
	obj_normal = NORMAL;
	tint = COLOR;
}

void fragment() {
	vec3 base = tint.rgb;
	float side = 1.0 - step(0.5, abs(obj_normal.y));
	float u = abs(obj_normal.x) > 0.5 ? local_pos.z : local_pos.x;
	float v = local_pos.y + size.y * 0.5;
	vec2 cell = vec2(floor(u / 3.2), floor(v / 3.3));
	float wx = fract(u / 3.2);
	float wy = fract(v / 3.3);
	float win = side * step(0.22, wx) * step(wx, 0.78) * step(0.3, wy) * step(wy, 0.8) * step(3.0, v) * step(v, size.y - 1.0);
	float lit = step(0.55, hash(mod(cell, 97.0) + mod(floor(size.xz * 3.0), 89.0))) * night_factor;
	vec3 glass = mix(vec3(0.16, 0.2, 0.25), vec3(1.0, 0.82, 0.5), lit);
	// ground-floor shop band
	float shop = side * step(v, 3.0) * step(0.6, v);
	vec3 col = mix(base, base * 0.55, shop);
	col = mix(col, glass, win);
	// roof slightly darker
	col = mix(col, base * 0.7, step(0.5, obj_normal.y));
	ALBEDO = col;
	ROUGHNESS = mix(0.9, 0.25, win);
	EMISSION = glass * win * lit * 1.4;
}
