shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_toon;

// Terreno cel-shaded estilo Zelda: Spirit Tracks / Wind Waker con iluminacion calibrada (sin sobreexposicion).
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
	float n_macro = value_noise(wp * 0.32);
	float n_micro = value_noise(wp * 1.9);

	vec3 col = v_color.rgb;
	// Variacion organica continua (rompe la rejilla sin aclarar en exceso)
	float lum_shift = (n_macro - 0.5) * 0.12 + (n_micro - 0.5) * 0.05;
	col = clamp(col + lum_shift, 0.0, 1.0);

	// Caras verticales de acantilado: estrias horizontales estilo Wind Waker
	float is_wall = 1.0 - smoothstep(0.45, 0.78, abs(v_world_normal.y));
	float strata = sin(v_world_pos.y * 11.0 + n_macro * 2.5) * 0.5 + 0.5;
	col = mix(col, col * (0.76 + strata * 0.22), is_wall);

	ALBEDO = col;
	ROUGHNESS = 0.94;
	SPECULAR = 0.04;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float band = smoothstep(-0.04, 0.08, ndotl);
	float highlight = smoothstep(0.55, 0.68, ndotl) * 0.10;
	float toon = mix(0.48, 0.96, band) + highlight;
	// En Godot 4 LIGHT_COLOR incluye factor PI (~3.1416), dividimos por PI para no quemar el terreno
	DIFFUSE_LIGHT += ALBEDO * (LIGHT_COLOR / 3.14159265) * ATTENUATION * toon;
}
