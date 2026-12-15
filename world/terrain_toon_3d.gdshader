shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_toon;

// Terreno cel-shaded estilizado estilo Zelda / Quaternius: colinas suaves, orillas arenosas y laderas rocosas.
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
	float n_macro = value_noise(wp * 0.28);
	float n_micro = value_noise(wp * 1.45);
	float n_tuft = value_noise(wp * 3.1);

	vec3 col = v_color.rgb;

	// Pinceladas cel-shaded suaves en praderas y caminos (cero rejilla cuadrada)
	float brush = (n_macro - 0.5) * 0.11 + (n_micro - 0.5) * 0.05;
	float blade = smoothstep(0.62, 0.78, n_tuft) * 0.05;
	col = clamp(col + brush + blade, 0.0, 1.0);

	// Orilla de arena humeda automatica al acercarse al nivel del agua (y = -0.18)
	float shore_band = (1.0 - smoothstep(-0.22, 0.05, v_world_pos.y)) * smoothstep(-0.55, -0.22, v_world_pos.y);
	vec3 wet_sand = vec3(0.76, 0.64, 0.43);
	col = mix(col, wet_sand, clamp(shore_band * 0.68, 0.0, 0.68));

	// Laderas inclinadas se vuelven automaticamente acantilado rocoso cel-shaded
	float slope = 1.0 - smoothstep(0.64, 0.86, clamp(v_world_normal.y, 0.0, 1.0));
	float strata = sin(v_world_pos.y * 10.0 + n_macro * 2.2) * 0.5 + 0.5;
	vec3 cliff_col = mix(vec3(0.41, 0.36, 0.32), vec3(0.50, 0.45, 0.40), strata);
	col = mix(col, cliff_col, clamp(slope * 0.92, 0.0, 0.92));

	ALBEDO = col;
	ROUGHNESS = 0.94;
	SPECULAR = 0.04;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float shadow_band = smoothstep(-0.08, 0.05, ndotl);
	float mid_band = smoothstep(0.32, 0.46, ndotl) * 0.14;
	float toon = mix(0.46, 0.88, shadow_band) + mid_band;
	DIFFUSE_LIGHT += ALBEDO * (LIGHT_COLOR / 3.14159265) * ATTENUATION * toon;
}
