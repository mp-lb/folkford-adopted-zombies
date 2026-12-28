shader_type spatial;
render_mode ambient_light_disabled, blend_mix, depth_draw_never;
// A bullet hole, lit like the wall it is in.
#include "volume.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL); }
void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ROUGHNESS = 1.0;
	EMISSION = c.rgb * (vol_on > 0.5 ? pow(sky_light(wpos, normalize(wnrm)), vec3(0.72)) * 1.45 : vec3(0.45, 0.49, 0.56));
}
