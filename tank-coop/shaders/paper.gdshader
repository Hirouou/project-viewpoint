shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D page : source_color, filter_nearest;
void fragment() { ALBEDO = texture(page, UV).rgb * vec3(0.85, 0.76, 0.62); ROUGHNESS = 1.0; }
void light() { if (!LIGHT_IS_DIRECTIONAL) { DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(dot(NORMAL, LIGHT), 0.0) / 3.14159; } }
