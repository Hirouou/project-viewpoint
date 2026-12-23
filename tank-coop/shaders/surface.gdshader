shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// One material for the whole game: picks the surface from a texture array and
// adds bump, worn bright edges, dirt next to them and fake rounded corners.

uniform sampler2DArray tex : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform float bump = 1.0;
uniform float indoor = 0.0;

varying vec4 ed;
varying float ew;

const float METAL[17] = float[17](0.25, 0.1, 0.55, 0.75, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.05, 0.0, 0.0, 0.0, 0.0);
const float ROUGH[17] = float[17](0.62, 0.58, 0.42, 0.36, 0.95, 0.8, 0.8, 0.42, 1.0, 0.6, 0.5, 0.95, 0.75, 1.0, 0.62, 0.85, 0.6);
const float WEAR[17] = float[17](1.0, 1.0, 1.0, 0.8, 0.55, 0.1, 0.7, 0.0, 0.0, 0.5, 0.0, 0.5, 0.8, 0.0, 0.0, 0.0, 0.0);

void vertex() {
	ed = CUSTOM0;
	ew = UV2.x;
}

vec2 border(vec4 e) { return min(e.xy, e.zw - e.xy); }

void fragment() {
	int l = int(COLOR.a * 31.0 + 0.5);
	vec3 vc = pow(COLOR.rgb, vec3(2.2));
	vec4 t = vec4(vec3(0.214), 0.6);
	vec3 n = normalize(NORMAL);
	if (l < 16) {
		vec3 q = vec3(UV, float(l));
		t = texture(tex, q);
		if (l == 5 || l == 15) {
			// open ground: let the grain melt away before it turns to moire
			float w = length(fwidth(UV));
			t = mix(t, textureLod(tex, q, 9.0), 0.45 + 0.5 * smoothstep(0.002, 0.014, w));
		}
		// bump from the height stored in alpha
		vec3 p1 = dFdx(VERTEX);
		vec3 p2 = dFdy(VERTEX);
		vec2 u1 = dFdx(UV);
		vec2 u2 = dFdy(UV);
		vec3 c1 = cross(p2, n);
		vec3 c2 = cross(n, p1);
		vec3 T = c1 * u1.x + c2 * u2.x;
		vec3 B = c1 * u1.y + c2 * u2.y;
		float inv = inversesqrt(max(max(dot(T, T), dot(B, B)), 1e-12));
		float fade = clamp(1.0 - length(fwidth(UV)) * 40.0, 0.0, 1.0);
		float hx = texture(tex, q + vec3(1.0 / 256.0, 0.0, 0.0)).a - t.a;
		float hy = texture(tex, q + vec3(0.0, 1.0 / 256.0, 0.0)).a - t.a;
		n = normalize(n - (T * hx + B * hy) * inv * bump * 1.3 * fade * (FRONT_FACING ? 1.0 : 1.0));
	}
	vec3 alb = t.rgb * vc * 4.6;
	alb = mix(vec3(dot(alb, vec3(0.35, 0.5, 0.15))), alb, 0.78);
	float rough = ROUGH[l];
	float metal = METAL[l];
	if (ew > 0.0 && ed.w > 0.0) {
		vec2 bd = border(ed);
		float d = min(bd.x, bd.y);
		float small = min(ed.z, ed.w);
		float w = min(ew, small * 0.16);
		float nz = (t.a - 0.6) * 1.6;
		float worn = smoothstep(w * 1.25, w * 0.15, d + nz * w) * WEAR[l];
		float dirt = smoothstep(w * 7.0, w * 1.2, d) * 0.45;
		alb *= 1.0 - dirt;
		float lum = dot(vc, vec3(0.4));
		alb = mix(alb, (vc * 0.7 + vec3(0.06, 0.05, 0.042) + lum * 0.4), worn * 0.8);
		rough = mix(rough, 0.38, worn * 0.6);
	}
	ALBEDO = alb;
	NORMAL = n;
	ROUGHNESS = clamp(rough + (0.6 - t.a) * 0.25, 0.2, 1.0);
	METALLIC = metal;
	SPECULAR = 0.45;
}

float ggx(float nh, float a) { float d = nh * nh * (a * a - 1.0) + 1.0; return a * a / (3.14159 * d * d + 1e-4); }

void light() {
	// the crew compartment is sealed: the sun never reaches it
	float on = (LIGHT_IS_DIRECTIONAL && indoor > 0.5) ? 0.0 : 1.0;
	float nl = max(dot(NORMAL, LIGHT), 0.0);
	vec3 h = normalize(LIGHT + VIEW);
	float a = ROUGHNESS * ROUGHNESS;
	vec3 f0 = mix(vec3(0.04), ALBEDO * 1.6 + 0.04, METALLIC);
	float s = min(ggx(max(dot(NORMAL, h), 0.0), a), 14.0) * 0.32;
	vec3 lc = LIGHT_COLOR * ATTENUATION * on;
	DIFFUSE_LIGHT += lc * nl / 3.14159 * (1.0 - METALLIC * 0.35);
	SPECULAR_LIGHT += lc * f0 * s * nl * SPECULAR_AMOUNT;
}
