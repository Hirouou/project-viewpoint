shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;
// Cheap screen-space contact shadows (runs at the low internal resolution).
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float radius = 0.22;
uniform float power = 1.25;

// compat renderer only exposes the depth texture inside fragment()
#define VP(uv, o) vec3 o; { vec4 q_ = INV_PROJECTION_MATRIX * vec4(vec3(uv, texture(depth_tex, uv).r) * 2.0 - 1.0, 1.0); o = q_.xyz / q_.w; }

void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0); }


void fragment() {
	VP(SCREEN_UV, p)
	vec2 px = 1.0 / VIEWPORT_SIZE;
	VP(SCREEN_UV + vec2(px.x, 0.0), r) r -= p;
	VP(SCREEN_UV - vec2(px.x, 0.0), l) l = p - l;
	VP(SCREEN_UV + vec2(0.0, px.y), u) u -= p;
	VP(SCREEN_UV - vec2(0.0, px.y), d) d = p - d;
	vec3 dx = abs(r.z) < abs(l.z) ? r : l;
	vec3 dy = abs(u.z) < abs(d.z) ? u : d;
	vec3 n = normalize(cross(dx, dy));
	if (n.z < 0.0) { n = -n; }
	float ang = fract(52.98 * fract(dot(floor(FRAGCOORD.xy), vec2(0.0671, 0.00584)))) * 6.283;
	float occ = 0.0;
	float rr = radius * max(1.0, -p.z * 0.06);
	vec2 sc = vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) * rr / max(-p.z, 0.05) * 0.5;
	for (int i = 0; i < 10; i++) {
		float a = ang + float(i) * 2.4;
		float k = (float(i) + 0.7) / 10.0;
		VP(SCREEN_UV + vec2(cos(a), sin(a)) * k * sc, v) v -= p;
		float len = length(v);
		occ += max(dot(v / max(len, 1e-4), n) - 0.12, 0.0) * smoothstep(rr * 2.2, rr * 0.5, len);
	}
	float ao = pow(clamp(1.0 - occ / 10.0 * 2.1, 0.0, 1.0), power);
	ALBEDO = vec3(mix(ao, 1.0, smoothstep(40.0, 90.0, -p.z)));
}
