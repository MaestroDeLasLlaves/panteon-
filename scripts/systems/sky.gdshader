shader_type sky;
// Cielo con degradado, disco solar y nubes cumulus animadas.

uniform vec3 top : source_color = vec3(0.16, 0.36, 0.68);
uniform vec3 horizon : source_color = vec3(0.66, 0.77, 0.90);
uniform vec3 ground : source_color = vec3(0.32, 0.33, 0.29);
uniform float coverage : hint_range(0.0, 1.0) = 0.45;
uniform float overcast : hint_range(0.0, 1.0) = 0.0;
uniform float dust : hint_range(0.0, 1.0) = 0.0;
uniform float flash = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void sky() {
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 col = mix(horizon, top, pow(up, 0.55));
	float sun = 0.0;
	if (LIGHT0_ENABLED) {
		float d = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		col += LIGHT0_COLOR * (pow(d, 900.0) * 14.0 + pow(d, 12.0) * 0.16);
		sun = pow(d, 6.0);
	}
	if (EYEDIR.y > 0.0) {
		vec2 uv = EYEDIR.xz / (EYEDIR.y + 0.12) * 1.5 + vec2(TIME * 0.006, 0.0);
		float n = fbm(uv);
		float cloud = smoothstep(1.0 - coverage - 0.05, 1.0 - coverage + 0.28, n);
		float shade = fbm(uv + vec2(0.09, 0.05));
		vec3 cc = mix(vec3(1.05, 1.03, 1.0), vec3(0.62, 0.68, 0.78), smoothstep(0.45, 0.75, shade)) + vec3(0.25, 0.18, 0.10) * sun;
		col = mix(col, cc, cloud * smoothstep(0.0, 0.16, EYEDIR.y));
	}
	if (EYEDIR.y < 0.0) {
		col = mix(horizon, ground, clamp(-EYEDIR.y * 6.0, 0.0, 1.0));
	}
	float lum = dot(col, vec3(0.3, 0.55, 0.15));
	col = mix(col, vec3(lum) * vec3(0.55, 0.60, 0.68) * (1.0 - 0.35 * overcast * overcast), overcast);
	col = mix(col, vec3(0.78, 0.55, 0.30) * (0.75 + 0.25 * up), dust * 0.8);
	col += vec3(0.8, 0.85, 1.0) * flash * flash * (0.4 + 0.6 * up);
	COLOR = col;
}
