shader_type spatial;
render_mode unshaded;

// Angular, glassy cloak: nearly invisible when settled, faceted artifacts when disturbed.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float disturb = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 grid = SCREEN_UV * vec2(70.0, 40.0);
	vec2 cell = floor(grid);
	vec2 f = fract(grid);
	float side = step(f.x, f.y);
	vec2 key = cell + vec2(side * 0.5, floor(TIME * 12.0 * disturb));
	vec2 jitter = vec2(hash(key), hash(key + 7.3)) - 0.5;
	vec3 col = texture(screen_tex, SCREEN_UV + jitter * (0.004 + 0.045 * disturb)).rgb;
	float seam = 1.0 - smoothstep(0.0, 0.08, min(abs(f.x - f.y), min(f.x, f.y)));
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	col += vec3(0.5, 0.8, 0.9) * (seam * disturb * 0.25 + rim * (0.03 + 0.35 * disturb));
	ALBEDO = col;
}
