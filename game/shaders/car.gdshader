shader_type spatial;
render_mode ambient_light_disabled;
// A car left standing in the street: paint, glass and trim in one material, under dust. Lit like the buildings (see world.gdshaderinc).
// Vertex colour, from art/scripts/cars.py: red is baked close-range shadow, green is paint, blue is glass.
#include "lighting.gdshaderinc"
#include "volume.gdshaderinc"
uniform vec3 paint : source_color = vec3(0.5);
uniform float dirt = 1.0;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D orm_tex : filter_linear_mipmap;  // green is roughness, blue is metalness
uniform sampler2D grime_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
varying float height;

void vertex() {
	height = VERTEX.y;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 part = COLOR.rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	vec3 alb = mix(mix(texture(albedo_tex, UV).rgb, paint * 0.68, part.g), vec3(0.012, 0.015, 0.018), part.b);
	float metal = orm.b * (1.0 - part.g) * (1.0 - part.b);
	float rough = mix(mix(orm.g, 0.30, part.g), 0.07, part.b);
	// Dust settles on what faces up, and road dirt climbs the sides.
	vec3 g = texture(grime_tex, abs(n.y) > 0.6 ? wpos.xz * 0.21 : vec2(wpos.x + wpos.z, -wpos.y) * 0.23).rgb;
	float dust = dirt * clamp(smoothstep(0.35, 1.0, n.y) * (0.16 + 0.30 * g.r) + smoothstep(0.75, 0.15, height) * (0.30 + 0.40 * g.g) + g.g * 0.12, 0.0, 0.75) * mix(1.0, 0.55, part.b);
	alb = mix(alb, vec3(0.23, 0.205, 0.175), dust);
	rough = mix(rough, 0.92, min(dust * 1.3, 1.0));
	metal *= 1.0 - dust;
	vec3 lm = pow(sky_light(wpos, n), vec3(0.72)) * 1.74 * mix(0.45, 1.0, part.r);
	vec3 wv = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	float nv = clamp(dot(n, wv), 0.02, 1.0);
	float occ = clamp(dot(lm, vec3(0.5)) + 0.12, 0.0, 1.0);
	vec3 spec = reflection(vec3(0.0, wpos.y, 3.0), reflect(-wv, n), rough) * env_brdf(mix(vec3(0.04), alb, metal), rough, nv) * occ;
	ALBEDO = alb;
	METALLIC = metal;
	ROUGHNESS = max(rough, 0.09);
	SPECULAR = 0.5;
	EMISSION = alb * (1.0 - metal) * lm + spec;
}
