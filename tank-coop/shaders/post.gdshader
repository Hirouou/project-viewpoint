shader_type canvas_item;
// Final grade on the low-res frame: crushed warm blacks, bleed, grain, dither.
uniform float levels = 36.0;
uniform float saturation = 1.0;
uniform float exposure = 1.0;
uniform vec3 shadow_tint = vec3(1.0);
uniform float vignette = 0.9;
uniform float danger = 0.0;
const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec2 ts = vec2(textureSize(TEXTURE, 0));
	ivec2 ip = ivec2(UV * ts);
	vec2 d = UV - 0.5;
	vec2 ca = d * dot(d, d) * 0.012;
	vec3 c = vec3(texture(TEXTURE, UV - ca).r, texture(TEXTURE, UV).g, texture(TEXTURE, UV + ca).b);
	// small bloom straight from neighbours
	vec3 b = vec3(0.0);
	for (int i = 0; i < 12; i++) {
		float a = float(i) * 2.4;
		float r = 2.0 + float(i) * 1.1;
		b += max(texture(TEXTURE, UV + vec2(cos(a), sin(a)) * r / ts).rgb - 0.55, 0.0);
	}
	c += b / 12.0 * 0.9;
	c *= exposure;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(l), c, saturation);
	c *= mix(shadow_tint, vec3(1.0), smoothstep(0.0, 0.45, l));
	c = mix(c, vec3(l * 1.5, l * 0.12, l * 0.06), danger * 0.6);
	c *= 1.0 - clamp(dot(d, d) * 2.0, 0.0, 1.0) * vignette;
	float g = fract(sin(dot(vec2(ip) + fract(TIME) * 91.0, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	c += g * 0.022;
	float bay = BAYER[(ip.x % 4) + (ip.y % 4) * 4] / 16.0 - 0.47;
	c = floor(c * levels + bay + 0.5) / levels;
	COLOR = vec4(c, 1.0);
}
