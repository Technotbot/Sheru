shader_type spatial;
// Procedural Mumbai facades for MultiMesh buildings (one draw call per chunk).
// INSTANCE_CUSTOM.xyz = building size in metres, .w = style:
//   0 modern glass tower, 1 Marine Drive art deco, 2 chawl with long galleries,
//   3 low-rise basti (tin, tarps, small windows).
// Instance color = wall tint. Every block gets monsoon streaks, AC boxes,
// a ground floor of shops (shutters + signboards that light up at night).
render_mode cull_back;

global uniform float night_factor;
global uniform float wetness;
varying vec3 local_pos;
varying vec3 size;
varying vec3 obj_normal;
varying vec4 tint;
varying float style;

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
float box(vec2 p, vec2 lo, vec2 hi) {
	return step(lo.x, p.x) * step(p.x, hi.x) * step(lo.y, p.y) * step(p.y, hi.y);
}

void vertex() {
	size = INSTANCE_CUSTOM.xyz;
	style = INSTANCE_CUSTOM.w;
	local_pos = VERTEX * size;
	obj_normal = NORMAL;
	tint = COLOR;
}

void fragment() {
	vec3 base = tint.rgb;
	float side = 1.0 - step(0.5, abs(obj_normal.y));
	float u = abs(obj_normal.x) > 0.5 ? local_pos.z : local_pos.x;
	u += size.x * 0.5 + size.z * 0.5;
	float v = local_pos.y + size.y * 0.5;
	float seed = hash(floor(size.xz * 3.0) + floor(size.y));
	int st = int(style + 0.5);

	float fh = st == 3 ? 2.8 : 3.15;            // floor height
	float bw = st == 0 ? 2.0 : (st == 3 ? 2.6 : 3.2);   // bay width
	vec2 cell = vec2(floor(u / bw), floor(v / fh));
	float wx = fract(u / bw);
	float wy = fract(v / fh);
	float upper = step(fh * 1.15, v) * step(v, size.y - 0.9);
	float roof_band = step(size.y - 0.9, v);

	vec3 col = base;
	float rough = 0.9;
	float metal = 0.0;
	float win = 0.0;
	float lit_k = step(0.5, hash(mod(cell, 97.0) + seed * 13.0));
	vec3 lamp = mix(vec3(1.0, 0.8, 0.5), vec3(0.85, 0.95, 1.0), step(0.6, hash(cell + 7.7)));   // bulb vs tubelight

	if (st == 0) {
		// glass curtain wall with spandrel bands
		float glass = upper * step(0.12, wy) * step(wy, 0.88);
		vec3 gcol = mix(vec3(0.16, 0.24, 0.3), vec3(0.32, 0.42, 0.5), vnoise(vec2(u * 0.05, v * 0.02)));
		col = mix(base * 0.85, gcol, glass);
		win = glass * step(0.06, wx) * step(wx, 0.94);
		rough = mix(0.8, 0.12, glass);
		metal = glass * 0.4;
	} else {
		float wl = st == 3 ? 0.3 : 0.22;
		float wr = st == 3 ? 0.62 : 0.78;
		win = side * upper * step(wl, wx) * step(wx, wr) * step(0.3, wy) * step(wy, 0.8);
		if (st == 3) {
			win *= step(0.35, hash(cell + seed));
		}
		vec3 glass = vec3(0.13, 0.15, 0.17);
		col = mix(col, glass, win);
		rough = mix(0.92, 0.3, win);
		if (st == 1) {
			// art deco: eyebrow sunshades over every window row, vertical fins,
			// a contrasting parapet band at the top
			float eyebrow = side * upper * step(0.8, wy) * step(wy, 0.88);
			col = mix(col, base * 1.12, eyebrow);
			float fin = side * upper * (1.0 - step(0.06, fract(u / (bw * 2.0)))) ;
			col = mix(col, base * 0.82, fin);
			float parapet = step(size.y - 2.2, v) * step(v, size.y - 1.4);
			col = mix(col, mix(base, vec3(0.42, 0.55, 0.52), 0.6), parapet * side);
		} else if (st == 2) {
			// chawl: a long open gallery on every floor (deep shadow, iron railing,
			// washing hung out)
			float gallery = side * upper * step(0.12, wy) * step(wy, 0.82);
			float rail = step(0.12, wy) * step(wy, 0.42);
			float bars = step(0.85, fract(u / 0.25)) * rail;
			float top_rail = step(0.4, wy) * step(wy, 0.44);
			vec3 g = mix(base * 0.32, vec3(0.08), 0.3);
			// doors along the gallery
			g = mix(g, vec3(0.22, 0.14, 0.09), step(0.35, wx) * step(wx, 0.6) * step(0.42, wy));
			// clothes on the line
			float cloth = step(0.62, hash(cell * 1.7 + 3.0)) * step(0.45, wy) * step(wy, 0.66) * step(fract(u / 0.7), 0.82);
			vec3 cc = vec3(hash(cell + 1.0), hash(cell + 2.0), hash(cell + 3.0)) * 0.7 + 0.2;
			g = mix(g, cc, cloth);
			col = mix(col, g, gallery);
			col = mix(col, vec3(0.12, 0.12, 0.13), gallery * max(bars, top_rail));
			win = gallery * step(0.35, wx) * step(wx, 0.6) * step(0.42, wy);
		} else {
			// basti: patchwork walls, blue tarps, rust, corrugated tin
			float patch = vnoise(vec2(u * 0.35, v * 0.5) + seed * 9.0);
			col = mix(col, vec3(0.2, 0.36, 0.62), step(0.78, patch) * side);
			col = mix(col, vec3(0.45, 0.3, 0.2), step(0.6, patch) * step(patch, 0.68) * side);
			col *= 0.92 + 0.08 * step(0.5, fract(u * 2.5)) * side;
		}
		// AC boxes beside some windows
		float ac = side * upper * step(0.7, hash(cell + seed * 3.1)) * box(vec2(wx, wy), vec2(0.8, 0.32), vec2(0.97, 0.5));
		col = mix(col, vec3(0.78, 0.78, 0.74), ac);
	}

	// monsoon stains running down from every sill
	float streak = vnoise(vec2(u * 1.6, 0.0) + seed * 17.0) * vnoise(vec2(u * 0.4, v * 0.05) + seed);
	float age = st == 0 ? 0.25 : (st == 1 ? 0.6 : 0.95);
	float stain = smoothstep(0.25, 0.6, streak) * (0.55 + 0.45 * (1.0 - wy)) * age * side * (1.0 - win);
	col *= 1.0 - stain * 0.38;
	col *= 0.9 + 0.1 * vnoise(vec2(u * 0.2, v * 0.2) + seed * 5.0);   // patchy repaint

	// ground floor: shop shutters and painted signboards
	float gf = side * step(0.0, v) * step(v, fh * 1.15);
	float shopbay = floor(u / 4.0);
	float shutter = gf * step(0.25, v) * step(v, 2.55) * step(0.08, fract(u / 4.0)) * step(fract(u / 4.0), 0.92);
	float open_ = step(0.45, hash(vec2(shopbay, seed * 31.0)));
	vec3 inside = vec3(0.14, 0.11, 0.08);
	vec3 shut = vec3(0.42, 0.44, 0.45) * (0.85 + 0.15 * step(0.5, fract(v * 7.0)));
	col = mix(col, mix(shut, inside, open_), shutter);
	float sign_ = gf * step(2.6, v) * step(v, 3.35) * step(0.04, fract(u / 4.0)) * step(fract(u / 4.0), 0.96);
	vec3 scol = vec3(hash(vec2(shopbay, 1.0)), hash(vec2(shopbay, 2.0)), hash(vec2(shopbay, 3.0)));
	scol = mix(scol, vec3(0.9, 0.75, 0.15), step(0.6, hash(vec2(shopbay, 4.0))));
	col = mix(col, scol * 0.85 + 0.1, sign_);
	// letters on the board
	float letters = sign_ * step(0.55, vnoise(vec2(u * 3.0, v * 5.0))) * step(0.12, fract(u / 4.0)) * step(fract(u / 4.0), 0.88);
	col = mix(col, vec3(0.08), letters * 0.8);

	// roof slab darker; roof band trim
	col = mix(col, base * 0.55, step(0.5, obj_normal.y));
	col = mix(col, col * 0.85, roof_band * side);
	// wet walls darken in the rain
	col *= 1.0 - wetness * 0.25 * side;

	float lit = lit_k * night_factor;
	ALBEDO = col;
	ROUGHNESS = mix(rough, rough * 0.6, wetness);
	METALLIC = metal;
	EMISSION = lamp * win * lit * 1.5 + scol * sign_ * night_factor * 0.9 * step(0.4, hash(vec2(shopbay, 9.0)))
		+ vec3(1.0, 0.75, 0.45) * shutter * open_ * night_factor * 0.5;
}
