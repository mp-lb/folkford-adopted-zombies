shader_type canvas_item;
// Vignette and grain. The grain also hides banding, since web builds have an 8-bit frame buffer.
void fragment() {
	vec2 p = UV - 0.5;
	float v = smoothstep(0.35, 0.95, length(p * vec2(1.15, 1.0)));
	float n = fract(sin(dot(FRAGCOORD.xy + fract(TIME) * 61.0, vec2(12.9898, 78.233))) * 43758.5453);
	float a = v * 0.34 + 0.02;
	COLOR = vec4(vec3(n * 0.02 / a), a);
}
