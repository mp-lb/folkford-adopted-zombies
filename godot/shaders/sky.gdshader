shader_type sky;
uniform sampler2D sky_tex : filter_linear, repeat_enable;
uniform float sky_max = 4.0;
void sky() {
	vec3 d = EYEDIR;
	vec2 uv = vec2(0.5 - atan(-d.z, d.x) / TAU, acos(clamp(d.y, -1.0, 1.0)) / PI);
	vec3 c = textureLod(sky_tex, uv, 0.0).rgb;
	c *= c * sky_max;
	COLOR = mix(c, vec3(dot(c, vec3(0.3, 0.59, 0.11))), 0.38) * vec3(1.04, 1.0, 0.95);
	if (LIGHT0_ENABLED) { COLOR += LIGHT0_COLOR * 5.0 * smoothstep(0.99985, 0.99995, dot(d, LIGHT0_DIRECTION)); }
}
