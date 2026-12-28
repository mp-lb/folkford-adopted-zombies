shader_type spatial;
render_mode ambient_light_disabled, blend_mix, depth_draw_never;
// Paint sprayed on a wall, lit like the wall.
#include "volume.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL); }
void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a * 0.9;
	ROUGHNESS = 0.9;
	EMISSION = c.rgb * pow(sky_light(wpos, normalize(mat3(INV_VIEW_MATRIX) * NORMAL)), vec3(0.72)) * 1.45;
}
