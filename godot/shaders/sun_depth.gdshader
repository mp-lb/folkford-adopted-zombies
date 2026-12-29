shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, ambient_light_disabled;
// How far each part of the town is from the sun, drawn once at load by city.gd and read by volume.gdshaderinc.
// The distance is written as three base-64 digits, each in the middle of its step, so that colour rounding cannot disturb it.
uniform mat4 sun_from;
varying highp vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	highp float d = floor(clamp((sun_from * vec4(wpos, 1.0)).z, 0.0, 1.0) * 262143.0);
	vec3 digit = vec3(floor(d / 4096.0), mod(floor(d / 64.0), 64.0), mod(d, 64.0));
	ALBEDO = (digit * 4.0 + 2.0) / 255.0;  // this viewport keeps colours as they are
}
