shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled;
// A collimated red dot: it marks where the rifle points, not where the glass is, so it stays true off-centre.
varying vec3 axis;
varying vec3 vert;
void vertex() { axis = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz); vert = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float a = acos(clamp(dot(normalize(vert), axis), -1.0, 1.0));
	float px = fwidth(a);
	float dot_ = 1.0 - smoothstep(0.0014, 0.0014 + px * 1.3, a);
	float halo = exp(-a * a / 0.000012) * 0.22;
	ALBEDO = vec3(1.0, 0.015, 0.005) * (dot_ * 1.5 + halo) + vec3(0.010, 0.018, 0.024);
	ALPHA = clamp(dot_ + 0.07, 0.0, 1.0);
}
