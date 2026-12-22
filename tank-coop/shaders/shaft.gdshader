shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Dusty light cone; tint and power follow the owner's mood.
uniform vec3 tint = vec3(1.0, 0.72, 0.40);
uniform float power = 0.22;
void fragment() {
	float rim = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	float len = pow(1.0 - UV.y * 2.0 * 0.5, 1.7);
	ALBEDO = tint * power * rim * len;
}
