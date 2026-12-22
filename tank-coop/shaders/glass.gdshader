shader_type spatial;
render_mode unshaded;
// Thick, dirty armoured glass showing a live camera outside the hull.
uniform sampler2D view : source_color, filter_nearest;
uniform float round_ = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float ns(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 e = min(UV, 1.0 - UV) * vec2(2.5, 1.0);
	float edge = smoothstep(0.0, 0.13, min(e.x, e.y) + (ns(UV * vec2(30.0, 12.0)) - 0.5) * 0.09);
	float dirt = smoothstep(0.45, 0.85, ns(UV * vec2(9.0, 4.0)) * 0.6 + ns(UV * vec2(34.0, 14.0)) * 0.4);
	vec3 c = texture(view, UV + (ns(UV * 14.0) - 0.5) * 0.006).rgb;
	c = c * vec3(1.0, 1.08, 1.18) * 1.5;
	c = mix(c, vec3(0.10, 0.08, 0.06), dirt * 0.28);
	float crack = smoothstep(0.012, 0.0, abs(UV.y - 0.95 + UV.x * 1.3 + (ns(UV * 24.0) - 0.5) * 0.09)) * step(0.52, UV.x);
	c += crack * 0.18;
	if (round_ > 0.5) {
		float r = length(UV - 0.5) * 2.0;
		if (r > 1.0) { discard; }
		edge = smoothstep(1.0, 0.72, r);
		c = c * vec3(1.15, 1.0, 0.72);
		float cr = min(abs(UV.x - 0.5), abs(UV.y - 0.5));
		c *= smoothstep(0.004, 0.012, cr);
	}
	ALBEDO = c * edge * edge;
}
