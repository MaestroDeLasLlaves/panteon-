shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
// Suelo mojado por material. surface: 0 asfalto, 1 losa/baldosa, 2 adoquín (agua solo en las juntas),
// 3 tierra/barro (agua turbia).

#include "res://scripts/world/wet.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(1.0);
uniform float uv_scale = 0.2;
uniform float base_rough = 0.88;
uniform float relief = 1.0;
uniform int surface = 0;

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = normalize(wnormal);
	vec3 a = abs(n);
	bool flat_top = a.y > 0.6;
	vec2 uv = flat_top ? wpos.xz : (a.x > a.z ? wpos.zy : wpos.xy);
	vec3 alb = texture(albedo_tex, uv * uv_scale).rgb * tint.rgb;
	vec3 nm = texture(normal_tex, uv * uv_scale).rgb * 2.0 - 1.0;
	float dist = length(VERTEX);
	// microdetalle de cerca: evita el suelo "borroso"
	float near = 1.0 - smoothstep(6.0, 22.0, dist);
	float grit = 0.0;
	if (near > 0.0) {
		grit = (vnoise(uv * 38.0) - 0.5) * near;
		alb *= 1.0 + grit * (surface == 3 ? 0.5 : 0.28);
	}
	float rough = base_rough;
	// desgaste y grietas selladas del asfalto
	if (surface == 0 && flat_top) {
		float wear = vnoise(wpos.xz * 0.11);
		alb *= 0.86 + 0.28 * wear;
		rough -= 0.12 * smoothstep(0.55, 0.9, wear);
		float line = abs(vnoise(wpos.xz * 0.55 + vec2(31.0, 3.0)) + vnoise(wpos.xz * 2.3) * 0.12 - 0.55);
		float crack = smoothstep(0.006, 0.002, line) * smoothstep(0.66, 0.8, vnoise(wpos.xz * 0.07 + vec2(9.0, 71.0)));
		crack *= 1.0 - smoothstep(30.0, 70.0, dist);
		alb = mix(alb, vec3(0.012), crack * 0.55);
		rough = mix(rough, 0.55, crack);
	}

	float water = 0.0;
	float damp = 0.0;
	if (flat_top && puddle_depth > 0.01) {
		float nz = puddle_noise(wpos.xz);
		float level = 0.82 - puddle_depth * (surface == 3 ? 0.42 : 0.32);
		if (surface == 2) {
			// las juntas son más oscuras que las piedras: ahí se queda el agua
			float joint = 1.0 - smoothstep(0.10, 0.22, dot(texture(albedo_tex, uv * uv_scale).rgb, vec3(0.333)));
			nz += joint * 0.28 - (1.0 - joint) * 0.14;
		}
		water = smoothstep(level, level + 0.035, nz);
		damp = smoothstep(level - 0.09, level, nz);  // borde húmedo y oscurecido
	}

	// superficie mojada (sin charco todavía)
	float porous = surface == 3 ? 0.45 : (surface == 0 ? 0.42 : 0.34);
	alb *= 1.0 - porous * max(wetness, damp);
	float wet_rough = surface == 3 ? 0.42 : (surface == 0 ? 0.24 : 0.34);
	rough = mix(rough, wet_rough, clamp(wetness * 0.85 + damp * 0.4, 0.0, 1.0));

	vec3 bent = n;
	if (flat_top) {
		bent = normalize(n + vec3(nm.x, 0.0, -nm.y) * relief * 0.55 + vec3(grit, 0.0, -grit) * 0.3);
	}
	if (water > 0.001) {
		vec3 murk = surface == 3 ? vec3(0.085, 0.052, 0.026) : alb * 0.45;
		float water_rough = surface == 3 ? 0.17 : 0.02;
		vec2 s = water_slope(wpos.xz, TIME);
		vec3 calm = normalize(vec3(-s.x * 0.35, 1.0, -s.y * 0.35));
		alb = mix(alb, murk, water * (surface == 3 ? 0.9 : 0.7));
		rough = mix(rough, water_rough, water);
		bent = normalize(mix(bent, calm, water));
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	SPECULAR = mix(0.4, 0.6, max(water, wetness));
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz) * (FRONT_FACING ? 1.0 : (bent.y < 0.0 ? -1.0 : 1.0));
}
