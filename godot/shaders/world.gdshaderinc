// Aged walls and ground. Included by world.gdshader (light baked in Blender) and city.gdshader (light traced at load).
#include "lighting.gdshaderinc"
#ifdef CITY
#include "volume.gdshaderinc"
uniform vec3 paint : source_color = vec3(1.0);
// Wind. Things bend more the further they are from the height that holds them: a tree's foot, a washing line, a ceiling.
uniform float gust = 0.0;       // set every frame, so that what is seen and what is heard agree
uniform float sway = 0.0;       // metres of movement, one metre from the fixed height
uniform float sway_from = 0.0;
uniform float sway_pow = 1.0;
uniform vec2 valance = vec2(0.0);  // the loose hem of an awning: its bottom and top
uniform float blow = 1.0;       // 0 indoors, where there is only a draught
#endif
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D under_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D grime_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D lightmap : filter_linear, repeat_disable, hint_default_white;
uniform float lm_max = 4.0;
uniform float metal = 0.0;
uniform float dirt = 1.0;
uniform float wet = 0.0;
uniform float peel = 0.0;
uniform float desat = 0.0;
uniform float gain = 1.0;
uniform float fill = 1.45;  // lifts baked light, since the 8-bit frame crushes deep shade
#ifndef CITY
varying vec3 wpos;
varying vec3 wnrm;
#endif

void vertex() {
#ifdef CITY
	float reach = pow(abs(VERTEX.y - sway_from), sway_pow) * sway;
	if (valance.y > 0.0) reach += (1.0 - smoothstep(valance.x, valance.y, VERTEX.y)) * step(valance.x - 0.03, VERTEX.y) * 0.05;
	if (reach > 0.0) {
		vec3 w0 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float push = mix(0.25, gust, blow);
		vec3 by = vec3(0.35, 0.0, 0.94) * (push * 0.7 + (0.25 + push) * 0.45 * sin(TIME * 2.1 + w0.x * 0.5 + w0.z * 0.7) + push * 0.18 * sin(TIME * 6.7 + w0.x * 3.1 + w0.y * 2.3 + w0.z * 1.7)) * reach;
		by.y = -0.25 * abs(by.z);
		VERTEX += (inverse(mat3(MODEL_MATRIX)) * by);
	}
#endif
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
#ifdef CITY
#define REFLECT_AT vec3(0.0, wpos.y, 3.0)
#else
#define REFLECT_AT wpos
#endif
void fragment() {
	vec3 gn = normalize(wnrm);
	vec3 alb = texture(albedo_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	vec3 tn = texture(normal_tex, UV).rgb * 2.0 - 1.0;
	tn.z = sqrt(max(1.0 - dot(tn.xy, tn.xy), 0.0));
	alb = mix(alb, vec3(dot(alb, vec3(0.3, 0.59, 0.11))), desat);
	alb *= mix(vec3(1.0), COLOR.rgb, orm.b) * gain;
#ifdef CITY
	alb *= paint;
#endif
	vec2 guv = abs(gn.y) > 0.6 ? wpos.xz * 0.055 : vec2(wpos.x + wpos.z, -wpos.y) * 0.075;
	vec3 g = texture(grime_tex, guv).rgb;
	float rough = orm.g;
	if (peel > 0.0) {
		float low = smoothstep(4.0, 0.2, wpos.y) * 0.22;
		float edge = g.b + (orm.r - 0.8) * 0.3 + low + (alb.r - 0.5) * 0.12;
		float p = smoothstep(1.12, 1.15, edge) * step(abs(gn.y), 0.5) * peel;
		alb = mix(alb * mix(1.0, 1.18, smoothstep(1.05, 1.12, edge)), texture(under_tex, UV * 1.5).rgb * 0.85, p);
	}
	float base = smoothstep(1.5 * g.r + 0.5, 0.0, wpos.y) * step(abs(gn.y), 0.5);
	alb *= mix(vec3(1.0), vec3(0.42, 0.39, 0.35), dirt * clamp(base * 0.75 + g.g * 0.42, 0.0, 0.85));
	alb *= mix(1.0, 0.72 + 0.42 * g.r, dirt);
	float puddle = 0.0;
	if (wet > 0.0) {
		float damp = smoothstep(0.30, 0.85, g.b) * wet;
		puddle = smoothstep(0.78, 0.92, g.b + (0.5 - orm.r) * 0.12) * wet;
		alb *= mix(1.0, 0.52, max(damp, puddle));
		rough = mix(mix(rough, rough * 0.55, damp), 0.04, puddle);
		tn.xy *= 1.0 - puddle * 0.96;
	}
	vec3 n = normalize(TANGENT * tn.x + BINORMAL * tn.y + NORMAL * tn.z);
	vec3 wn = normalize(mat3(INV_VIEW_MATRIX) * n);
#ifdef CITY
	// Light traced for this layout, times the model's own baked close-range shadow.
	float close = texture(lightmap, UV2).r;
	vec3 lm = pow(sky_light(wpos, normalize(mix(gn, wn, 0.35))), vec3(0.72)) * fill * 1.2 * mix(0.32, 1.0, close * close);
#else
	vec3 lm = texture(lightmap, UV2).rgb;
	lm = pow(lm * lm * lm_max * vec3(2.05, 2.2, 2.4) + vec3(0.014, 0.018, 0.025), vec3(0.72)) * fill;  // the same lift as in volume.gdshaderinc
#endif
	// The lightmap has no direction, so relief is suggested by how far the bump leans to the sky.
	lm *= clamp(1.0 + (wn.y - gn.y) * 0.7 - (1.0 - dot(wn, gn)) * 0.7, 0.45, 1.4);
	vec3 wv = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	float nv = clamp(dot(wn, wv), 0.02, 1.0);
	vec3 f0 = mix(vec3(0.04), alb, metal);
	float occ = clamp(dot(lm, vec3(0.5)) + 0.12, 0.0, 1.0) * orm.r;
	vec3 spec = reflection(REFLECT_AT, reflect(-wv, wn), rough) * env_brdf(f0, rough, nv) * occ;
	ALBEDO = alb;
	METALLIC = metal;
	ROUGHNESS = max(rough, 0.09);
	SPECULAR = 0.5;
	NORMAL = n;
	EMISSION = alb * (1.0 - metal) * lm * orm.r + spec;
}
