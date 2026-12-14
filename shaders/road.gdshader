shader_type spatial;
// Road surface. UV.x = distance along the road (m), UV.y = -0.5..0.5 across.
// COLOR.r = 1 for arterial (two lanes each way), 0 for local.
render_mode cull_disabled;

global uniform float wetness;
varying float arterial;

void vertex() { arterial = COLOR.r; }

void fragment() {
	vec3 asphalt = vec3(0.19, 0.19, 0.2);
	float across = UV.y;
	float along = UV.x;
	float dash = step(0.5, fract(along / 6.0));
	float centre = step(abs(across), 0.012) * dash;
	float edge = step(0.46, abs(across)) * step(abs(across), 0.48);
	float lanes = arterial * step(abs(abs(across) - 0.25), 0.008) * dash;
	vec3 paint = vec3(0.92, 0.9, 0.8);
	vec3 col = asphalt;
	col = mix(col, vec3(0.9, 0.75, 0.2), centre * arterial);
	col = mix(col, paint, centre * (1.0 - arterial));
	col = mix(col, paint, lanes + edge * 0.7);
	ALBEDO = col * (1.0 - wetness * 0.35);
	ROUGHNESS = mix(0.85, 0.15, wetness);
	METALLIC = wetness * 0.2;
}
