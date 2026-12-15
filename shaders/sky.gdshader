shader_type sky;
// Mumbai sky: gradient with warm coastal haze, sun / moon disc and glow,
// drifting two-layer clouds, a few stars through the city glow at night.
// Cheap enough for phones (no loops beyond 2 noise octaves, no textures).

uniform vec3 top_color : source_color = vec3(0.32, 0.5, 0.78);
uniform vec3 horizon_color : source_color = vec3(0.86, 0.8, 0.7);
uniform vec3 ground_color : source_color = vec3(0.36, 0.34, 0.31);
uniform vec3 cloud_color : source_color = vec3(1.0, 0.98, 0.94);
uniform vec3 cloud_shade : source_color = vec3(0.55, 0.57, 0.62);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.35;
uniform float night = 0.0;
uniform float dusk = 0.0;
uniform float overcast = 0.0;
uniform float sun_size = 0.9994;
uniform vec3 city_glow : source_color = vec3(0.42, 0.26, 0.16);

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	// sky gradient: thick haze band near the horizon, like humid coastal air
	float t = pow(clamp(h, 0.0, 1.0), 0.45);
	vec3 col = mix(horizon_color, top_color, t);
	// city light pollution: warm glow low in the night sky
	col += city_glow * night * exp(-max(h, 0.0) * 6.0) * 0.6;
	// below the horizon: ground haze
	col = mix(col, mix(horizon_color, ground_color, clamp(-h * 4.0, 0.0, 1.0)), step(h, 0.0));

	vec3 ld = LIGHT0_DIRECTION;
	float mu = dot(d, ld);
	// sun or moon: disc + forward-scatter glow in the haze
	float disc = smoothstep(sun_size, sun_size + 0.0004, mu);
	float glow = pow(max(mu, 0.0), 8.0) * 0.35 + pow(max(mu, 0.0), 64.0) * 0.6;
	vec3 lc = LIGHT0_COLOR;
	float vis = (1.0 - overcast * 0.85) * step(-0.02, h);
	col += lc * glow * vis * mix(1.0, 0.35, night) * (1.0 + dusk);
	col = mix(col, lc * mix(6.0, 1.6, night), disc * vis);

	// stars (few: city glow and haze wash most of them out)
	if (night > 0.0 && h > 0.05) {
		vec2 sp = d.xz / (h + 0.3) * 180.0;
		float s = step(0.9965, hash(floor(sp)));
		float tw = 0.6 + 0.4 * sin(TIME * 2.0 + hash(floor(sp) + 7.0) * 30.0);
		col += vec3(s * tw * night * (1.0 - overcast) * smoothstep(0.05, 0.4, h)) * 0.8;
	}

	// clouds on a plane above the city
	if (h > 0.0) {
		vec2 cp = d.xz / (h + 0.12) * 1.6 + vec2(TIME * 0.006, TIME * 0.002);
		float n = vnoise(cp) * 0.65 + vnoise(cp * 2.7 + 3.1) * 0.35;
		float cover = mix(cloud_cover, 0.95, overcast);
		float c = smoothstep(1.0 - cover, 1.0 - cover + 0.32, n) * smoothstep(0.0, 0.12, h);
		vec3 lit_c = mix(cloud_color, cloud_color * lc, 0.5 + dusk * 0.5);
		vec3 cc = mix(lit_c, cloud_shade, clamp((n - 0.5) * 1.6, 0.0, 1.0) * 0.7 + overcast * 0.4);
		cc = mix(cc, vec3(0.06, 0.06, 0.09) + city_glow * 0.5, night * 0.9);
		col = mix(col, cc, c * 0.92);
	}
	COLOR = col;
}
