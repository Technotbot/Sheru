shader_type canvas_item;
// Colour-blind assist (daltonize): simulate how the scene looks to the player's
// colour vision, then move the lost contrast into channels they can see.
// mode 1 = protanopia, 2 = deuteranopia, 3 = tritanopia.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform int mode = 0;

vec3 to_lms(vec3 c) {
	return vec3(
		17.8824 * c.r + 43.5161 * c.g + 4.11935 * c.b,
		3.45565 * c.r + 27.1554 * c.g + 3.86714 * c.b,
		0.0299566 * c.r + 0.184309 * c.g + 1.46709 * c.b);
}

vec3 to_rgb(vec3 l) {
	return vec3(
		0.0809444479 * l.x - 0.130504409 * l.y + 0.116721066 * l.z,
		-0.0102485335 * l.x + 0.0540193266 * l.y - 0.113614708 * l.z,
		-0.000365296938 * l.x - 0.00412161469 * l.y + 0.693511405 * l.z);
}

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	vec3 lms = to_lms(c);
	vec3 sim = lms;
	if (mode == 1) {
		sim.x = 2.02344 * lms.y - 2.52581 * lms.z;
	} else if (mode == 2) {
		sim.y = 0.494207 * lms.x + 1.24827 * lms.z;
	} else if (mode == 3) {
		sim.z = -0.395913 * lms.x + 0.801109 * lms.y;
	}
	vec3 err = c - to_rgb(sim);
	vec3 shift = vec3(0.0, 0.7 * err.r + err.g, 0.7 * err.r + err.b);
	COLOR = vec4(clamp(c + shift, 0.0, 1.0), 1.0);
}
