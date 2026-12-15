shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_toon;

// Agua 3D cel-shaded azul turquesa/cobalto estilo Zelda: Wind Waker / Spirit Tracks.
uniform vec4 shallow_color : source_color = vec4(0.10, 0.54, 0.76, 0.86);
uniform vec4 deep_color : source_color = vec4(0.05, 0.28, 0.55, 0.93);
uniform vec4 foam_color : source_color = vec4(0.86, 0.96, 1.0, 0.90);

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
	v_depth_factor = COLOR.r;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(wp.x * 1.4 + TIME * 2.2) * 0.03 + cos(wp.z * 1.3 - TIME * 1.9) * 0.03;
	VERTEX.y += wave;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv1 = v_world_pos.xz * 0.55 + vec2(TIME * 0.14, TIME * 0.09);
	vec2 uv2 = v_world_pos.xz * 0.45 - vec2(TIME * 0.11, -TIME * 0.12);
	float n1 = noise2d(uv1);
	float n2 = noise2d(uv2);
	float caustic = n1 * n2;

	vec3 base = mix(shallow_color.rgb, deep_color.rgb, clamp(v_depth_factor, 0.0, 1.0));
	// Aros cel-shaded suaves en lugar de manchas blancas grandes
	float foam_ring = smoothstep(0.46, 0.50, caustic) * (1.0 - smoothstep(0.54, 0.60, caustic));
	float shore_foam = smoothstep(0.28, 0.05, v_depth_factor) * smoothstep(0.48, 0.58, sin(TIME * 2.6 + n1 * 6.0) * 0.22 + n1);

	vec3 final_col = mix(base, foam_color.rgb, clamp(foam_ring * 0.55 + shore_foam * 0.45, 0.0, 0.72));
	ALBEDO = final_col;
	ALPHA = mix(shallow_color.a, deep_color.a, v_depth_factor);
	ROUGHNESS = 0.42;
	SPECULAR = 0.16;
}
