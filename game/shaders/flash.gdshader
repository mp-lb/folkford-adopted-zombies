shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
uniform float seed = 0.0;
uniform float star = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float spikes = 0.45 + 0.35 * abs(sin(a * 2.5 + seed)) + 0.2 * sin(a * 7.0 + seed * 3.1);
	float edge = star > 0.5 ? spikes : 0.8;
	float b = smoothstep(edge, 0.0, r);
	ALBEDO = mix(vec3(1.0, 0.42, 0.12), vec3(1.0, 0.9, 0.65), b * b) * b * b * 5.0;
}
