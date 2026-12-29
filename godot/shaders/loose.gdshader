shader_type spatial;
render_mode ambient_light_disabled, cull_disabled;
// Birds and blown paper. INSTANCE_CUSTOM: x 1 in flight, y wing beat, z how far the head is down.
#include "volume.gdshaderinc"
uniform float gain = 1.0;
void vertex() {
	float out_ = abs(VERTEX.x) - 0.07;
	if (INSTANCE_CUSTOM.w > 0.5) {
		if (out_ > 0.0) {
			float s = sign(VERTEX.x);
			float a = sin(INSTANCE_CUSTOM.y) * 0.95 + 0.15;
			vec3 open = vec3(s * (0.07 + out_ * cos(a)), VERTEX.y + out_ * sin(a), VERTEX.z);
			vec3 shut = vec3(s * (0.055 - out_ * 0.12), VERTEX.y - 0.015 - out_ * 0.10, VERTEX.z * 0.8 + 0.02 + out_ * 0.45);
			VERTEX = mix(shut, open, INSTANCE_CUSTOM.x);
		} else if (VERTEX.z < -0.06) {
			float k = clamp((-VERTEX.z - 0.06) / 0.10, 0.0, 1.0) * INSTANCE_CUSTOM.z;
			VERTEX.y -= k * 0.15; VERTEX.z -= k * 0.02;
		}
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
void fragment() {
	vec3 n = normalize(wnrm) * (FRONT_FACING ? 1.0 : -1.0);
	ALBEDO = COLOR.rgb * gain;
	ROUGHNESS = 0.9;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	EMISSION = ALBEDO * pow(sky_light(wpos, n), vec3(0.72)) * 1.45;
}
