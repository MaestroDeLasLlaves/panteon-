// Ruido y charcos compartidos por el suelo y el terreno. PuddleSystem.gd repite puddle_noise()
// bit a bit para que ruedas y pies salpiquen justo donde se ve el agua.

global uniform float wetness;       // superficie mojada (0..1)
global uniform float puddle_depth;  // agua acumulada: se llena lloviendo y se evapora despacio
global uniform float rain_amount;
global uniform vec4 splash0;        // x, z, edad (s), fuerza
global uniform vec4 splash1;
global uniform vec4 splash2;
global uniform vec4 splash3;

float hash21(vec2 cell) {
	uvec2 q = uvec2(ivec2(cell));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h = (h ^ (h >> 16u)) * 2246822519u;
	return float(h >> 8u) * (1.0 / 16777216.0);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float puddle_noise(vec2 p) {
	return vnoise(p * 0.21) * 0.65 + vnoise(p * 0.57 + vec2(17.0, 5.0)) * 0.27 + vnoise(p * 1.9) * 0.08;
}

// Gotas: anillos que se abren en celdas de 0,6 m. Devuelve la pendiente (x, z) que añaden.
vec2 rain_ripples(vec2 p, float t) {
	vec2 slope = vec2(0.0);
	for (int k = 0; k < 2; k++) {
		vec2 q = p / 0.6 + vec2(float(k) * 0.5, float(k) * 0.37);
		vec2 cell = floor(q);
		float phase = fract(t * 1.35 + hash21(cell + float(k) * 41.0));
		vec2 centre = vec2(0.3) + 0.4 * vec2(hash21(cell + 7.0), hash21(cell + 13.0));
		vec2 d = q - cell - centre;
		float r = length(d);
		float ring = sin((r - phase * 0.42) * 45.0) * smoothstep(0.07, 0.0, abs(r - phase * 0.42)) * (1.0 - phase);
		slope += d / max(r, 0.001) * ring;
	}
	return slope * 0.5;
}

vec2 splash_ring(vec2 p, vec4 s) {
	vec2 d = p - s.xy;
	float r = length(d);
	float front = s.z * 1.4 + 0.12;
	if (s.w <= 0.0 || r > front + 0.4) {
		return vec2(0.0);
	}
	float ring = sin((r - front) * 24.0) * smoothstep(0.35, 0.0, abs(r - front)) * clamp(1.0 - s.z * 0.8, 0.0, 1.0);
	return d / max(r, 0.001) * ring * s.w * 0.45;
}

vec2 water_slope(vec2 p, float t) {
	vec2 s = splash_ring(p, splash0) + splash_ring(p, splash1) + splash_ring(p, splash2) + splash_ring(p, splash3);
	if (rain_amount > 0.02) {
		s += rain_ripples(p, t) * clamp(rain_amount * 1.3, 0.0, 1.0);
	}
	return s;
}
