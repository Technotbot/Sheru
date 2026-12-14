shader_type spatial;
// Fake street-lamp light on the ground: an additive warm pool that only
// shows at night (no real lights, so it costs nothing on phones).
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

global uniform float night_factor;
global uniform float wetness;
uniform vec3 lamp : source_color = vec3(1.0, 0.62, 0.28);

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float k = pow(clamp(1.0 - r, 0.0, 1.0), 2.2);
	ALBEDO = lamp * k * night_factor * (1.1 + wetness * 0.5);
}
