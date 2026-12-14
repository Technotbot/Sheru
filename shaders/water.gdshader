shader_type spatial;
// Arabian Sea off Marine Drive: 4 Gerstner swells moving toward the shore
// (same maths as world/ocean.gd so floating things ride the same waves),
// fresnel sky reflection, sun glint, foam where waves meet the sea wall
// (depth texture) and on wave crests, darker and choppier in the rain.
render_mode cull_back, depth_draw_always, specular_schlick_ggx, shadows_disabled;

global uniform float night_factor;
global uniform float wetness;
uniform vec3 deep : source_color = vec3(0.03, 0.14, 0.19);
uniform vec3 shallow : source_color = vec3(0.10, 0.30, 0.32);
uniform vec3 foam_col : source_color = vec3(0.86, 0.9, 0.9);
uniform float amp = 0.22;
uniform float fade_start = 210.0;
uniform float fade_end = 290.0;

varying vec3 wpos;
varying float crest;

// wave: dir.xy, steepness, wavelength
// (keep in sync with world/ocean.gd) swells roll in from the west onto the wall
const vec4 W0 = vec4(0.96, 0.28, 0.16, 60.0);
const vec4 W1 = vec4(0.82, -0.57, 0.14, 34.0);
const vec4 W2 = vec4(0.99, 0.12, 0.12, 19.0);

vec3 gerstner(vec4 w, vec3 p, float t, inout vec3 tangent, inout vec3 binormal) {
	float k = 6.28318 / w.w;
	float c = sqrt(9.8 / k);
	vec2 d = normalize(w.xy);
	float f = k * (dot(d, p.xz) - c * t);
	float a = w.z / k;
	tangent += vec3(-d.x * d.x * (w.z * sin(f)), d.x * (w.z * cos(f)), -d.x * d.y * (w.z * sin(f)));
	binormal += vec3(-d.x * d.y * (w.z * sin(f)), d.y * (w.z * cos(f)), -d.y * d.y * (w.z * sin(f)));
	return vec3(d.x * (a * cos(f)), a * sin(f), d.y * (a * cos(f)));
}

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tg = vec3(1.0, 0.0, 0.0);
	vec3 bn = vec3(0.0, 0.0, 1.0);
	float a = amp * (1.0 + wetness * 0.4);
	vec3 o = vec3(0.0);
	o += gerstner(W0, p, TIME, tg, bn);
	o += gerstner(W1, p, TIME, tg, bn);
	o += gerstner(W2, p, TIME, tg, bn);
	// waves fade out toward the edge of the camera-following grid
	float fade = 1.0 - smoothstep(fade_start, fade_end, length(p.xz - NODE_POSITION_WORLD.xz));
	o *= a * fade;
	VERTEX += o;
	crest = clamp(o.y * 0.9, 0.0, 1.0);
	NORMAL = normalize(cross(bn, tg));
	wpos = p + o;
}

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
	// small ripples on top of the swell
	vec2 q = wpos.xz;
	float r1 = vnoise(q * 0.35 + vec2(TIME * 0.4, TIME * 0.1));
	float r2 = vnoise(q * 0.9 - vec2(TIME * 0.3, -TIME * 0.5));
	vec3 rip = vec3((r1 - 0.5) * 0.35, 0.0, (r2 - 0.5) * 0.35) * (1.0 + wetness);
	vec3 n = normalize(NORMAL + (VIEW_MATRIX * vec4(rip, 0.0)).xyz);
	NORMAL = n;

	float fres = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 4.0);
	vec3 body = mix(shallow, deep, 0.35 + 0.65 * fres);
	body *= mix(1.0, 0.25, night_factor);
	body = mix(body, body * vec3(0.8, 0.85, 0.85), wetness);

	// foam: hugging the wall / anything in the water, and on steep crests
	float fn = vnoise(q * 1.7 + vec2(TIME * 0.6, 0.0));
	float crest_f = smoothstep(0.6, 0.95, crest + fn * 0.3) * 0.6;
	float foam = clamp(crest_f * step(0.45, fn), 0.0, 1.0);

	ALBEDO = mix(body, foam_col * mix(1.0, 0.35, night_factor), foam);
	ROUGHNESS = mix(0.06, 0.8, foam) + wetness * 0.08;
	METALLIC = 0.0;
	SPECULAR = mix(0.5, 0.2, foam);
	// more sky in the reflection at grazing angles
	// at night the sea catches the warm glow of the Queen's Necklace
	EMISSION = vec3(0.32, 0.2, 0.1) * night_factor * (0.15 + fres * 0.6) * (0.6 + 0.4 * r1);
	RIM = 0.0;
	ALPHA = mix(0.94, 1.0, foam);
	// darken the body toward the viewer (looking down into the water)
	ALBEDO *= mix(0.7, 1.0, fres);
}
