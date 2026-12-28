shader_type canvas_item;
// Suppression and wounds: blurred, dark, drained edges. The rect is hidden when there is nothing to show.
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float pressure = 0.0;
uniform float hurt = 0.0;
uniform float pain = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.15, 1.0);
	float r = length(p);
	float edge = smoothstep(0.10, 0.62, r);
	float w = edge * pressure * 0.010 + pain * 0.004;
	vec3 c = texture(screen, SCREEN_UV).rgb;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 2.39996;
		c += texture(screen, SCREEN_UV + vec2(cos(a), sin(a) * 1.6) * w * sqrt((float(i) + 1.0) / 8.0)).rgb;
	}
	c /= 9.0;
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, vec3(g), clamp(pressure * 0.45 * edge + hurt * 0.55, 0.0, 0.85));
	c *= 1.0 - edge * (pressure * 0.55 + hurt * 0.35);
	c = mix(c, vec3(0.20, 0.01, 0.0), clamp(smoothstep(0.22, 0.75, r) * (hurt * 0.42 + pain * 0.45), 0.0, 0.8));
	COLOR = vec4(c, 1.0);
}
