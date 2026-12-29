shader_type spatial;
render_mode ambient_light_disabled, blend_mix, depth_draw_never;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D lightmap : filter_linear, repeat_disable;
uniform float lm_max = 4.0;
void fragment() {
	vec4 c = texture(albedo_tex, UV);
	vec3 lm = texture(lightmap, UV2).rgb;
	ALBEDO = c.rgb;
	ALPHA = c.a * 0.9;
	ROUGHNESS = 0.9;
	EMISSION = c.rgb * lm * lm * lm_max;
}
