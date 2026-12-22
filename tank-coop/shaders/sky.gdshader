shader_type sky;
uniform float gloom = 1.0;
uniform vec3 glow : source_color = vec3(0.0);
uniform vec3 haze = vec3(0.158, 0.170, 0.193);
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ns(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { s += a * ns(p); p = p * 2.07 + 7.3; a *= 0.5; }
	return s;
}
void sky() {
	vec3 d = EYEDIR;
	float y = max(d.y, 0.0);
	vec2 p = d.xz / (y + 0.16) * 0.9 + vec2(TIME * 0.006, 0.0);
	float c = fbm(p + fbm(p * 0.7) * 1.1);
	vec3 dark = vec3(0.075, 0.084, 0.102);
	vec3 mid = vec3(0.21, 0.22, 0.24);
	vec3 lit = vec3(0.62, 0.60, 0.55);
	float side = pow(max(dot(normalize(d.xz + 1e-4), normalize(vec2(0.35, -1.0))), 0.0), 1.5);
	vec3 col = mix(dark, mid, smoothstep(0.28, 0.55, c));
	col = mix(col, lit, smoothstep(0.50, 0.78, c) * (0.25 + 0.75 * side) * smoothstep(0.02, 0.25, y));
	col = mix(haze + glow * (0.25 + side), col + glow * side * 0.7, smoothstep(0.0, 0.20 + 0.3 * step(0.01, glow.r), y));
	COLOR = col * gloom;
}
