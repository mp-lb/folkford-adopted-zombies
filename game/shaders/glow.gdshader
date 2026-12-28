shader_type spatial;
render_mode unshaded;
uniform vec3 tint = vec3(0.55, 0.85, 1.0);
uniform float power = 3.0;
void fragment() { ALBEDO = tint * power; }
