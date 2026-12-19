shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Fachada paramétrica. UV = (metros a lo largo del muro, metros sobre la base), UV2 = (largo del muro,
// estilo + 0.5 si lleva balcones). Las ventanas se reparten según el largo de cada muro y siempre
// dejan margen en las esquinas. Escaparates y ventanas con interior simulado (parallax).
// Estilos: 0 revoco, 1 muro cortina, 2 nave, 3 casco antiguo, 4 liso, 5 ladrillo, 6 revoco con locales.

const float FH = 3.1;       // altura de planta
const float MARGIN = 0.75;  // distancia mínima de un hueco a la esquina

varying vec3 wpos;
varying vec3 wnormal;
varying vec3 cam;
varying vec4 vcol;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	cam = INV_VIEW_MATRIX[3].xyz;
	vcol = COLOR;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

float band(float x, float a, float b, float aa) {
	return smoothstep(a - aa, a + aa, x) * (1.0 - smoothstep(b - aa, b + aa, x));
}

// Habitación tras el cristal: caja de w x h x d vista desde el punto p (metros) con el rayo r.
vec3 room(vec2 p, vec2 size, float depth, vec3 r, float seed, bool shop) {
	r.z = max(r.z, 0.02);
	float tz = depth / r.z;
	float tx = r.x > 0.0 ? (size.x - p.x) / max(r.x, 0.001) : p.x / max(-r.x, 0.001);
	float ty = r.y > 0.0 ? (size.y - p.y) / max(r.y, 0.001) : p.y / max(-r.y, 0.001);
	float t = min(tz, min(tx, ty));
	vec3 h = vec3(p, 0.0) + r * t;
	vec3 wall = 0.22 + 0.3 * vec3(hash21(vec2(seed, 1.0)), hash21(vec2(seed, 2.0)), hash21(vec2(seed, 3.0))) * 0.8;
	vec3 col;
	if (t == tz) {
		col = wall;
		if (shop) {  // estanterías con género
			float shelf = step(0.82, fract(h.y * 2.2));
			vec2 item = vec2(floor(h.x * 5.0), floor(h.y * 2.2));
			vec3 goods = 0.15 + 0.6 * vec3(hash21(item + seed), hash21(item + 3.0), hash21(item + 9.0));
			col = mix(mix(wall, goods, step(h.y, size.y * 0.72) * step(fract(h.x * 5.0), 0.8)), vec3(0.3, 0.2, 0.12), shelf);
		} else {      // un mueble o un cuadro
			float obj = band(h.x, size.x * 0.2, size.x * 0.55, 0.01) * band(h.y, 0.0, 0.9 + hash21(vec2(seed, 7.0)), 0.01);
			col = mix(col, wall * 0.45, obj);
		}
	} else if (t == ty) {
		col = r.y > 0.0 ? vec3(0.75) : vec3(0.28, 0.2, 0.14);
		if (r.y > 0.0 && shop) {
			col += step(abs(fract(h.z * 0.9) - 0.5), 0.12) * 0.6;
		}
	} else {
		col = wall * 0.75;
	}
	return col * mix(1.0, 0.55, clamp(h.z / depth, 0.0, 1.0));
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float len = UV2.x;
	int style = int(UV2.y + 0.01);
	bool balconies = fract(UV2.y) > 0.25;
	float seed = floor(vcol.a * 255.0);
	float aa = max(fwidth(u), fwidth(v)) + 0.001;
	float dist = distance(cam, wpos);
	vec3 n = normalize(wnormal);
	vec3 base = pow(vcol.rgb, vec3(2.2));

	// muro: moteado, suciedad en la base, impostas y ladrillo
	vec3 col = base * (0.9 + 0.2 * vnoise(vec2(u * 2.3 + seed, v * 2.3))) * (0.95 + 0.1 * vnoise(vec2(u, v) * 17.0));
	col *= mix(0.72, 1.0, smoothstep(0.0, 1.4, v + vnoise(vec2(u * 3.0, seed)) * 0.5));
	float rough = 0.9;
	float metal = 0.0;
	if (style == 5) {
		float row = floor(v / 0.075);
		float bx = u / 0.23 + 0.5 * mod(row, 2.0);
		float mortar = 1.0 - smoothstep(0.08, 0.14, min(fract(v / 0.075), fract(bx) * 3.0));
		col *= 0.86 + 0.28 * hash21(vec2(floor(bx), row));
		col = mix(col, vec3(0.45, 0.42, 0.38), mortar * (1.0 - smoothstep(10.0, 30.0, dist)));
	}
	if (style == 2) {  // chapa grecada
		col *= 0.82 + 0.18 * abs(sin(u * 14.0)) * (1.0 - smoothstep(20.0, 60.0, dist)) + 0.1;
		rough = 0.55;
		metal = 0.35;
	}

	float floor_i = floor(v / FH);
	float fy = v - floor_i * FH;
	if (style != 4 && style != 2 && style != 1) {
		col = mix(col, base * 1.35 + 0.03, band(fy, 0.0, 0.16, aa) * step(1.0, v));  // imposta
		// pilastras de esquina con almohadillado
		float corner = 1.0 - smoothstep(0.32 - aa, 0.32 + aa, min(u, len - u));
		vec3 stone = (base * 0.55 + vec3(0.28, 0.26, 0.22)) * (1.0 - 0.3 * band(fract(v / 0.62) * 0.62, 0.0, 0.04, aa));
		col = mix(col, stone, corner);
	}

	float win = 0.0;    // cristal
	float frame = 0.0;
	vec3 inside = vec3(0.0);
	bool shop = style == 6 && v < FH;
	float module = style == 1 ? 1.55 : (style == 2 ? 6.0 : (style == 3 ? 2.5 : 3.0));
	if (shop) {
		module = 3.5;
	}
	float count = floor((len - 2.0 * MARGIN) / module);
	vec3 T = normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 d = normalize(wpos - cam);
	vec3 ray = vec3(dot(d, T), d.y, -dot(d, n));
	if (count >= 1.0 && style != 4) {
		float off = (len - count * module) * 0.5;
		float x = u - off;
		if (x > 0.0 && x < count * module) {
			float i = floor(x / module);
			float cx = x - i * module;
			vec2 rect = style == 3 ? vec2(0.7, 1.8) : vec2(0.55, module - 0.55);
			vec2 high = vec2(0.95, 2.5);
			if (style == 3) {
				high = vec2(0.8, 2.45);
			}
			if (style == 1) {
				rect = vec2(0.05, module - 0.05);
				high = vec2(0.35, FH - 0.05);
			}
			if (style == 2) {
				rect = vec2(1.0, module - 1.0);
				high = floor_i >= 1.0 ? vec2(1.2, 2.2) : vec2(10.0, 10.0);
				if (v < 3.6 && mod(i + seed, 3.0) < 1.0) {  // portón de chapa
					col = mix(col, vec3(0.09, 0.1, 0.11) + 0.03 * step(0.5, fract(v * 4.0)), band(cx, 1.0, module - 1.0, aa));
				}
			}
			bool door_col = balconies && count >= 2.0 && mod(i, 2.0) > 0.5 && floor_i >= 1.0;
			if (door_col) {
				high.x = 0.18;
			}
			if (shop) {
				rect = vec2(0.18, module - 0.18);
				high = vec2(0.12, 2.55);
				// rótulo del local
				vec3 sign_col = 0.08 + 0.5 * vec3(hash21(vec2(i, seed)), hash21(vec2(seed, i + 5.0)), hash21(vec2(i + 9.0, seed)));
				float sign = band(v, 2.68, 3.06, aa) * band(cx, 0.1, module - 0.1, aa);
				float letters = band(v, 2.78, 2.96, aa) * step(0.45, hash21(vec2(floor(cx * 7.0), i + seed))) * band(cx, 0.5, module - 0.5, aa);
				col = mix(col, mix(sign_col, vec3(0.85), letters * (1.0 - smoothstep(15.0, 40.0, dist))), sign);
			}
			win = band(cx, rect.x, rect.y, aa) * band(fy, high.x, high.y, aa);
			float outer = band(cx, rect.x - 0.09, rect.y + 0.09, aa) * band(fy, high.x - 0.09, high.y + 0.09, aa);
			float mid = (rect.x + rect.y) * 0.5;
			float mullion = 1.0 - smoothstep(0.025, 0.025 + aa, abs(cx - mid));
			frame = clamp(outer - win + win * mullion * (style == 1 ? 0.0 : 1.0), 0.0, 1.0);
			win *= 1.0 - frame;
			if (style == 3) {  // contraventanas
				vec3 wood = mix(vec3(0.05, 0.14, 0.08), vec3(0.14, 0.07, 0.03), step(0.5, hash21(vec2(seed, 4.0))));
				float shut = (band(cx, rect.x - 0.42, rect.x - 0.06, aa) + band(cx, rect.y + 0.06, rect.y + 0.42, aa)) * band(fy, high.x, high.y, aa);
				col = mix(col, wood * (0.8 + 0.3 * step(0.5, fract(v * 9.0))), shut);
			}
			// alféizar y sombra del dintel
			col = mix(col, vec3(0.55, 0.52, 0.46), band(fy, high.x - 0.17, high.x - 0.07, aa) * band(cx, rect.x - 0.14, rect.y + 0.14, aa) * step(0.3, high.x));
			if (win > 0.01) {
				float cell_seed = hash21(vec2(i + seed * 3.1, floor_i + 1.0)) * 91.0;
				vec2 p = vec2(cx - rect.x, fy - high.x);
				vec2 size = vec2(rect.y - rect.x, FH);
				if (dist < 70.0) {
					inside = room(p, size, shop ? 3.5 : 2.6, ray, cell_seed, shop);
				} else {
					inside = vec3(0.14, 0.13, 0.12);
				}
				if (!shop && style != 1) {
					float blind = step(0.72, hash21(vec2(cell_seed, 2.0)));
					float drop = high.y - (high.y - high.x) * hash21(vec2(cell_seed, 3.0)) * 0.8;
					inside = mix(inside, vec3(0.55, 0.53, 0.47) * (0.85 + 0.15 * step(0.5, fract(v * 11.0))), blind * step(drop, fy));
					float curtain = step(0.6, hash21(vec2(cell_seed, 5.0))) * step(abs(cx - mid), 10.0) * (1.0 - band(cx, rect.x + 0.35, rect.y - 0.35, aa));
					inside = mix(inside, vec3(0.5, 0.35, 0.3) * (0.8 + 0.2 * sin(cx * 40.0)), curtain);
				}
			}
		}
	}

	vec3 frame_col = style == 1 ? vec3(0.1, 0.11, 0.12) : (style == 3 ? vec3(0.62, 0.58, 0.5) : vec3(0.72, 0.72, 0.7));
	if (shop) {
		frame_col = vec3(0.04, 0.04, 0.045);
	}
	col = mix(col, frame_col, frame);
	rough = mix(rough, 0.45, frame);
	metal = mix(metal, 0.0, frame);
	// cristal: interior apagado y reflejo del cielo y la calle según el ángulo
	float fres = 0.04 + 0.96 * pow(1.0 - clamp(dot(-d, n), 0.0, 1.0), 4.0);
	vec3 glass_tint = style == 1 ? mix(vec3(0.10, 0.17, 0.24), base, 0.5) : vec3(0.06, 0.08, 0.1);
	col = mix(col, glass_tint, win * (shop ? 0.1 : (style == 1 ? 0.85 : 0.45)));
	rough = mix(rough, 0.04, win);
	metal = mix(metal, style == 1 ? 0.75 : 0.25 + fres * 0.5, win);
	ALBEDO = col * (1.0 - win * (shop ? 0.85 : 0.5));
	EMISSION = inside * win * (1.0 - fres) * (shop ? 0.55 : (style == 1 ? 0.12 : 0.22));
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.5;
}
