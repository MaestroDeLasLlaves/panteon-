shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Piel: color teñido + variación de tono, poros, brillo desigual, dispersión bajo la superficie
// y oclusión por vértice (cálida). Capas de pecas, cicatrices y tatuajes.

uniform sampler2D base_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float detail_scale = 34.0;
uniform sampler2D tex_freckles : source_color, hint_default_transparent;
uniform sampler2D tex_scar_cheek : source_color, hint_default_transparent;
uniform sampler2D tex_scar_brow : source_color, hint_default_transparent;
uniform sampler2D tex_tattoo_arms : source_color, hint_default_transparent;
uniform sampler2D tex_tattoo_neck : source_color, hint_default_transparent;
uniform sampler2D tex_tattoo_torso : source_color, hint_default_transparent;
uniform sampler2D tex_moles : source_color, hint_default_transparent;
uniform sampler2D tex_wrinkles : source_color, hint_default_transparent;
uniform sampler2D tex_stubble : source_color, hint_default_transparent;
uniform sampler2D tex_tattoo_legs : source_color, hint_default_transparent;
uniform float use_moles = 0.0;
uniform float use_wrinkles = 0.0;
uniform float use_stubble = 0.0;
uniform float use_tattoo_legs = 0.0;
uniform vec3 stubble_color : source_color = vec3(0.17, 0.11, 0.07);
uniform float use_freckles = 0.0;
uniform float use_scar_cheek = 0.0;
uniform float use_scar_brow = 0.0;
uniform float use_tattoo_arms = 0.0;
uniform float use_tattoo_neck = 0.0;
uniform float use_tattoo_torso = 0.0;

vec3 layer(vec3 c, vec4 t, float use, vec3 k) {
	return mix(c, t.rgb * k, t.a * use);
}

void fragment() {
	vec3 c = texture(base_tex, UV).rgb * tint;
	c = layer(c, texture(tex_freckles, UV), use_freckles, tint);
	c = layer(c, texture(tex_scar_cheek, UV), use_scar_cheek, tint);
	c = layer(c, texture(tex_scar_brow, UV), use_scar_brow, tint);
	c = layer(c, texture(tex_moles, UV), use_moles, tint);
	c = layer(c, texture(tex_wrinkles, UV), use_wrinkles, tint);
	vec4 st = texture(tex_stubble, UV);
	c = mix(c, stubble_color * 0.7, st.a * use_stubble);
	c = layer(c, texture(tex_tattoo_legs, UV), use_tattoo_legs, vec3(1.0));
	c = layer(c, texture(tex_tattoo_arms, UV), use_tattoo_arms, vec3(1.0));
	c = layer(c, texture(tex_tattoo_neck, UV), use_tattoo_neck, vec3(1.0));
	c = layer(c, texture(tex_tattoo_torso, UV), use_tattoo_torso, vec3(1.0));
	float pore = texture(detail_a, UV * detail_scale).r;
	float blotch = texture(detail_a, UV * 11.0).r - 0.93;
	float blood = texture(detail_a, UV * 6.0 + vec2(0.37)).r - 0.93;
	c *= 1.0 + (pore - 0.93) * 0.9 + blotch * 0.55;
	c *= vec3(1.0 + blood * 0.35, 1.0 - blood * 0.30, 1.0 - blood * 0.25);
	float ao = COLOR.r;
	// Sangre bajo la piel: las zonas ocluidas (orejas, nariz, pliegues) enrojecen en vez de oscurecer gris.
	c *= mix(vec3(0.66, 0.30, 0.24), vec3(1.0), clamp(ao * 1.05, 0.0, 1.0));
	// Microrrelieve a dos escalas: poro fino + ondulación media, rompe el aspecto de plástico liso.
	vec3 n1 = texture(detail_n, UV * detail_scale).rgb;
	vec3 n2 = texture(detail_n, UV * detail_scale * 0.31 + vec2(0.13)).rgb;
	NORMAL_MAP = mix(n1, n2, 0.35);
	NORMAL_MAP_DEPTH = 0.75;
	// Dispersión falsa: en el borde (fresnel) la piel se tiñe de rojo cálido, como la luz atravesando oreja/nariz.
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	c = mix(c, c * vec3(1.18, 0.78, 0.68), fres * 0.55);
	ALBEDO = c;
	// Piel mate con brillo graso solo en parches (frente/nariz) y velo de pelusa en el borde.
	float oil = smoothstep(0.55, 0.95, texture(detail_a, UV * 3.7).r);
	ROUGHNESS = clamp(0.62 + (0.93 - pore) * 1.4 - blotch * 0.5 - oil * 0.16, 0.42, 0.82);
	SPECULAR = 0.26 + oil * 0.10;
	SSS_STRENGTH = 0.45;
	BACKLIGHT = vec3(0.22, 0.07, 0.04);
	RIM = 0.22;
	RIM_TINT = 0.7;
}
