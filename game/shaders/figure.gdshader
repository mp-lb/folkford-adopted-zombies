shader_type spatial;
// Soldiers and machines: one painted sheet each. Vertex colour marks white armour (red) and lamps (green).
render_mode ambient_light_disabled;
#include "lighting.gdshaderinc"
#include "volume.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D probe_tex : filter_linear, repeat_disable, hint_default_white;
uniform float lm_max = 4.0;
uniform vec3 lamp = vec3(1.65, 2.55, 3.0);
uniform float ambient = -1.0;  // set when a map has no baked light
uniform vec3 tint : source_color = vec3(1.0);
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL); }
void fragment() {
	vec3 orm = texture(orm_tex, UV).rgb;
	vec3 alb = texture(albedo_tex, UV).rgb * mix(vec3(1.0), tint, COLOR.r);
	float metal = orm.b;
	vec3 tn = texture(normal_tex, UV).rgb * 2.0 - 1.0;
	tn.z = sqrt(max(1.0 - dot(tn.xy, tn.xy), 0.0));
	vec3 n = normalize(TANGENT * tn.x + BINORMAL * tn.y + NORMAL * tn.z);
	vec3 wn = normalize(mat3(INV_VIEW_MATRIX) * n);
	// Baked light one metre above the ground stands in for light probes.
	vec3 pr = texture(probe_tex, (wpos.xz + 36.0) / 72.0).rgb;
	pr = ambient < 0.0 ? pow(pr * pr * lm_max, vec3(0.72)) * 2.3 : vec3(0.90, 0.96, 1.04) * ambient;
	vec3 amb = pr * mix(vec3(0.40, 0.36, 0.31), vec3(1.0), wn.y * 0.5 + 0.5) * smoothstep(-0.3, 0.9, wpos.y + 0.35);
	if (vol_on > 0.5) { pr = pow(sky_light(wpos + vec3(0.0, 0.1, 0.0), wn), vec3(0.72)) * 1.75; amb = pr; }
	vec3 wv = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	vec3 f0 = mix(vec3(0.04), alb, metal);
	vec3 spec = reflection(vol_on > 0.5 ? vec3(0.0, wpos.y, 3.0) : wpos, reflect(-wv, wn), orm.g) * env_brdf(f0, orm.g, clamp(dot(wn, wv), 0.02, 1.0)) * clamp(dot(pr, vec3(0.5)), 0.1, 1.0);
	ALBEDO = alb * (1.0 - COLOR.g);
	METALLIC = metal;
	ROUGHNESS = orm.g;
	NORMAL = n;
	EMISSION = mix(alb * (1.0 - metal) * amb * orm.r + spec * mix(orm.r, 1.0, 0.3), lamp, COLOR.g);
}
