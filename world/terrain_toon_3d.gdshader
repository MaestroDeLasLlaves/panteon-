shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_toon;

// Terreno cel-shaded estilo Zelda: Spirit Tracks / Wind Waker con detalle organico por bioma.
varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_color;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_color = COLOR;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float n_macro = value_noise(wp * 0.22);
	float n_micro = value_noise(wp * 1.65);

	vec3 col = v_color.rgb;
	// Variacion suave de pasto / arena / roca
	float lum_shift = (n_macro - 0.5) * 0.14 + (n_micro - 0.5) * 0.07;

	// Si es cara lateral (acantilado), estrias horizontales estilo Wind Waker
	float is_wall = 1.0 - smoothstep(0.45, 0.78, abs(v_world_normal.y));
	float strata = sin(v_world_pos.y * 12.0 + n_macro * 2.5) * 0.5 + 0.5;
	col = mix(col + lum_shift, col * (0.78 + strata * 0.22), is_wall);

	// Lineas suaves de ladrillo/borde superior en acantilados
	float top_rim = smoothstep(0.15, 0.45, v_world_normal.y) * smoothstep(0.75, 0.98, fract(v_world_pos.y * 1.33));
	col = mix(col, col * 1.10, top_rim * 0.3);

	ALBEDO = clamp(col, 0.0, 1.0);
	ROUGHNESS = 0.88;
	SPECULAR = 0.08;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	// Bandas cel-shaded limpias (luz calida + sombra suave azulada)
	float band = smoothstep(-0.08, 0.06, ndotl);
	float mid_band = smoothstep(0.35, 0.48, ndotl) * 0.18;
	float toon = mix(0.46, 1.0, band) + mid_band;
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * toon * 0.92;
}
