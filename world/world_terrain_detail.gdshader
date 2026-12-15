shader_type canvas_item;

uniform float macro_scale = 0.012;
uniform float micro_scale = 0.055;
uniform float variation_strength = 0.085;
uniform float water_shimmer_speed = 1.4;

varying vec2 v_world_pos;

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
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a < 0.01) {
		COLOR = tex;
	} else {
		float n_macro = value_noise(v_world_pos * macro_scale);
		float n_micro = value_noise(v_world_pos * micro_scale + vec2(17.3, 9.1));
		float shade = ((n_macro * 0.65 + n_micro * 0.35) - 0.5) * variation_strength;

		// Brillo sutil y organico sobre zonas predominantemente azules/turquesas (agua)
		float is_water = clamp((tex.b - max(tex.r, tex.g) * 0.78) * 3.0, 0.0, 1.0);
		float wave = value_noise(v_world_pos * 0.045 + vec2(TIME * water_shimmer_speed, TIME * 0.35));
		float sparkle = smoothstep(0.76, 0.96, wave) * 0.09 * is_water;

		vec3 col = tex.rgb * (1.0 + shade) + vec3(0.08, 0.14, 0.18) * sparkle;
		COLOR = vec4(clamp(col, 0.0, 1.0), tex.a);
	}
}
