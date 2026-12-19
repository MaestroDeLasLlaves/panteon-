shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Fachadas de ciudad en MultiMesh: el color llega por instancia y las ventanas se dibujan aquí.
// INSTANCE_CUSTOM: x = cota de la base, y = estilo (0 pisos, 1 torre de vidrio, 2 nave, 3 antiguo, 4 liso)

varying vec3 wpos;
varying vec3 wnormal;
varying flat vec4 data;
varying flat vec3 tint;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	data = INSTANCE_CUSTOM;
	tint = COLOR.rgb;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 base = pow(tint, vec3(2.2));
	float style = data.y;
	float v = wpos.y - data.x;
	float u = abs(wnormal.x) > 0.5 ? wpos.z : wpos.x;
	float rough = 0.9;
	float metal = 0.0;
	vec3 col = base * (0.9 + 0.1 * hash(floor(vec2(u, v) * 3.0)));
	if (wnormal.y > 0.6) {
		col = vec3(0.10, 0.10, 0.11) * (0.8 + 0.4 * hash(floor(wpos.xz)));
	} else if (style < 3.5) {
		vec2 cell = style > 0.5 && style < 1.5 ? vec2(1.6, 3.4) : vec2(3.0, 3.1);
		vec2 f = fract(vec2(u, v) / cell);
		vec2 id = floor(vec2(u, v) / cell);
		float glass = 0.0;
		if (style < 0.5) glass = step(0.22, f.x) * step(f.x, 0.78) * step(0.3, f.y) * step(f.y, 0.82);
		else if (style < 1.5) glass = step(0.06, f.x) * step(0.12, f.y);
		else if (style < 2.5) glass = step(0.3, f.x) * step(f.x, 0.7) * step(4.2, v) * step(v, 5.6);
		else glass = step(0.34, f.x) * step(f.x, 0.66) * step(0.22, f.y) * step(f.y, 0.86);
		if (style < 0.5 && v < 3.0) glass = step(0.08, f.x) * step(f.x, 0.92) * step(0.1, f.y) * step(f.y, 0.85);
		if (glass > 0.5) {
			col = mix(vec3(0.015, 0.03, 0.06), vec3(0.10, 0.16, 0.25), hash(id));
			rough = 0.08;
			metal = 0.55;
		} else if (style > 2.5 && f.y < 0.1) {
			col = base * 0.55;
		}
		if (v < 0.5) col = base * 0.45;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
}
