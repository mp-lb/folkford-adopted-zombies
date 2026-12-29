shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled;
// A ball of light with a soft edge. fade runs from 1 to 0.
uniform float fade = 1.0;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	float lick = 0.65 + 0.35 * sin(p.x * 17.0 + p.y * 11.0) * sin(p.y * 23.0 - p.z * 13.0);
	ALBEDO = mix(vec3(1.0, 0.28, 0.06), vec3(1.0, 0.85, 0.55), edge * fade) * 3.5;
	ALPHA = edge * lick * fade;
}
