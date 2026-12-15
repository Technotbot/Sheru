shader_type spatial;
// White water where the swell breaks on the Marine Drive sea wall.
// UV.x = metres along the wall, UV.y = 0 at the wall .. 1 out at sea.
render_mode cull_disabled, depth_draw_never, shadows_disabled, unshaded;

global uniform float night_factor;
global uniform float wetness;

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

void fragment() {
	float along = UV.x;
	float out_ = UV.y;
	// each set of waves pushes foam in, then it drains back
	float surge = 0.5 + 0.5 * sin(TIME * 0.9 + along * 0.07) * (0.8 + 0.2 * sin(along * 0.013 + TIME * 0.3));
	float reach = mix(0.25, 0.95, surge);
	float n = vnoise(vec2(along * 1.6, out_ * 12.0 - TIME * 0.8)) * 0.55 + vnoise(vec2(along * 4.3, out_ * 26.0 + TIME)) * 0.45;
	float band = (1.0 - smoothstep(reach * 0.5, reach, out_ + (n - 0.5) * 0.3));
	// solid white right at the wall, breaking into lace further out
	float lace = max(smoothstep(0.38, 0.5, n) * band, (1.0 - smoothstep(0.0, 0.12, out_)) * surge);
	vec3 col = vec3(0.9, 0.93, 0.93) * mix(1.0, 0.28, night_factor);
	ALBEDO = col;
	ALPHA = clamp(lace * (0.85 + wetness * 0.15), 0.0, 1.0);
}
