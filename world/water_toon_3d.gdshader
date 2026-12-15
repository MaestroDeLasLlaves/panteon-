shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_toon;

// Agua 3D cel-shaded estilo Zelda: Wind Waker / Spirit Tracks con ondas y espuma.
uniform vec4 shallow_color : source_color = vec4(0.18, 0.68, 0.86, 0.80);
uniform vec4 deep_color : source_color = vec4(0.08, 0.42, 0.72, 0.88);
uniform vec4 foam_color : source_color = vec4(0.92, 0.98, 1.0, 0.92);

varying vec3 v_world_pos;
varying float v_depth_factor;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	v_depth_factor = COLOR.r; // 0.0 orilla, 1.0 profundo
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(wp.x * 1.4 + TIME * 2.2) * 0.035 + cos(wp.z * 1.3 - TIME * 1.9) * 0.035;
	VERTEX.y += wave;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv1 = v_world_pos.xz * 0.42 + vec2(TIME * 0.14, TIME * 0.09);
	vec2 uv2 = v_world_pos.xz * 0.36 - vec2(TIME * 0.11, -TIME * 0.12);
	float n1 = noise2d(uv1);
	float n2 = noise2d(uv2);
	float caustic = n1 * n2;

	vec3 base = mix(shallow_color.rgb, deep_color.rgb, clamp(v_depth_factor, 0.0, 1.0));
	// Bandas cel-shaded de espuma y brillos tipo Wind Waker
	float foam_band = smoothstep(0.46, 0.52, caustic);
	float shore_foam = smoothstep(0.32, 0.0, v_depth_factor) * smoothstep(0.38, 0.52, sin(TIME * 3.0 + v_depth_factor * 14.0) * 0.25 + n1);

	vec3 final_col = mix(base, foam_color.rgb, clamp(foam_band * 0.48 + shore_foam * 0.72, 0.0, 0.90));
	ALBEDO = final_col;
	ALPHA = mix(shallow_color.a, deep_color.a, v_depth_factor);
	ROUGHNESS = 0.22;
	SPECULAR = 0.55;
}
