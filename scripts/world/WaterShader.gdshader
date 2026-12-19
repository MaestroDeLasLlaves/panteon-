shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
// Agua (mar, ríos, embalses, fuentes): dos capas de oleaje cruzadas, Fresnel, refracción según la
// profundidad, cáusticas, espuma en orillas y pilares y reflejo de pantalla propio (el SSR de Godot
// no toca materiales que leen la pantalla). El cielo y las sondas los refleja el especular normal.

#include "res://scripts/world/wet.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D waves_a : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D waves_b : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 shallow : source_color = vec3(0.16, 0.55, 0.56);
uniform vec3 deep : source_color = vec3(0.015, 0.13, 0.22);
uniform int ssr_steps = 28;   // 0 = solo cielo (preset portátil)

varying vec3 wpos;

float swell(vec2 p, float t) {
	return sin(p.x * 0.55 + t * 1.1) * 0.5 + sin(p.y * 0.71 - t * 0.9) * 0.35 + sin((p.x + p.y) * 1.3 + t * 1.7) * 0.15;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += swell(wpos.xz, TIME) * 0.035;
}

vec3 view_at(vec2 uv, float d, mat4 inv_proj) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.xyz / v.w;
}

void fragment() {
	vec2 p = wpos.xz;
	float dist = length(VERTEX);
	vec2 a = texture(waves_a, p * 0.085 + vec2(0.018, 0.011) * TIME).rg * 2.0 - 1.0;
	vec2 b = texture(waves_b, p * 0.21 + vec2(-0.027, 0.022) * TIME).rg * 2.0 - 1.0;
	float calm = 1.0 - smoothstep(60.0, 320.0, dist) * 0.7;
	vec2 slope = (a * 0.16 + b * 0.10) * calm + water_slope(p, TIME) * 0.3;
	vec3 wn = normalize(vec3(slope.x, 1.0, slope.y));
	vec3 n = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	if (!FRONT_FACING) {
		n = -n;
	}

	// fondo visto a través del agua
	float d0 = texture(depth_tex, SCREEN_UV).r;
	vec3 bottom = view_at(SCREEN_UV, d0, INV_PROJECTION_MATRIX);
	float thick = max(VERTEX.z - bottom.z, 0.0);
	vec2 ruv = SCREEN_UV + slope * 0.09 * clamp(thick, 0.0, 1.0) / max(1.0, dist * 0.12);
	vec3 rb = view_at(ruv, texture(depth_tex, ruv).r, INV_PROJECTION_MATRIX);
	if (rb.z > VERTEX.z) {  // eso está por delante del agua: sin deformar
		ruv = SCREEN_UV;
		rb = bottom;
	}
	vec3 bottom_w = (INV_VIEW_MATRIX * vec4(rb, 1.0)).xyz;
	float vdepth = max(wpos.y - bottom_w.y, 0.0);
	vec3 refr = textureLod(screen_tex, ruv, 0.0).rgb;

	// cáusticas suaves en los bajos
	float c1 = texture(noise_tex, bottom_w.xz * 0.19 + vec2(0.021, 0.013) * TIME).r;
	float c2 = texture(noise_tex, bottom_w.xz * 0.23 - vec2(0.017, 0.024) * TIME).r;
	float caustic = pow(clamp(1.0 - abs(c1 - c2) * 2.2, 0.0, 1.0), 7.0);
	refr *= 1.0 + caustic * 1.4 * smoothstep(0.05, 0.4, vdepth) * (1.0 - smoothstep(1.2, 3.5, vdepth));

	float absorb = 1.0 - exp(-max(vdepth, thick * 0.25) * 0.55);
	refr *= mix(vec3(1.0), shallow * 1.5, clamp(vdepth * 0.7, 0.0, 0.85));
	float f = 0.02 + 0.98 * pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 5.0);

	// reflejo de pantalla: puentes, edificios, barcos y orillas
	vec3 hit_col = vec3(0.0);
	float hit_w = 0.0;
	if (ssr_steps > 0 && FRONT_FACING) {
		vec3 flat_n = normalize(mix((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, n, 0.45));
		vec3 dir = reflect(-VIEW, flat_n);
		float stride = max(0.25, dist * 0.02);
		vec3 q = VERTEX;
		for (int i = 0; i < ssr_steps; i++) {
			q += dir * stride;
			stride *= 1.14;
			vec4 clip = PROJECTION_MATRIX * vec4(q, 1.0);
			if (clip.w <= 0.0) {
				break;
			}
			vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
			if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
				break;
			}
			float d = texture(depth_tex, uv).r;
			vec3 s = view_at(uv, d, INV_PROJECTION_MATRIX);
			float behind = s.z - q.z;
			if (behind > 0.0 && behind < stride * 1.6 + 0.6 && d > 0.00001) {
				hit_col = textureLod(screen_tex, uv, 0.0).rgb;
				vec2 edge = smoothstep(vec2(0.0), vec2(0.08), uv) * (1.0 - smoothstep(vec2(0.92), vec2(1.0), uv));
				hit_w = edge.x * edge.y;
				break;
			}
		}
	}

	// espuma: orillas, muelles, pilares, cascos y el propio agente (donde hay poca agua)
	float foam_noise = texture(noise_tex, p * 0.45 + vec2(0.04, 0.02) * TIME).r * texture(noise_tex, p * 0.9 - vec2(0.03, 0.05) * TIME).r;
	float lap = 0.06 * sin(TIME * 1.7 + p.x * 0.9 + p.y * 0.7);
	float shore = 1.0 - smoothstep(0.03, 0.38 + lap, vdepth);
	float foam = shore * smoothstep(0.14, 0.3, foam_noise + shore * 0.12);
	foam = max(foam, clamp(length(splash_ring(p, splash0) + splash_ring(p, splash1) + splash_ring(p, splash2) + splash_ring(p, splash3)) * 1.6, 0.0, 0.8));
	foam *= 1.0 - smoothstep(35.0, 110.0, dist);  // de lejos el dibujo parpadea

	ALBEDO = mix(deep * absorb * (1.0 - f), vec3(0.85), foam);
	EMISSION = (refr * (1.0 - absorb) * (1.0 - f) + hit_col * f * hit_w) * (1.0 - foam);
	ROUGHNESS = mix(0.04, 0.6, max(foam, smoothstep(80.0, 400.0, dist) * 0.5));
	SPECULAR = 0.5 * (1.0 - hit_w);
	NORMAL = n;
	ALPHA = 1.0;
}
