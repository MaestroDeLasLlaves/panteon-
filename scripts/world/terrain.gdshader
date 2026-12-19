shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Terreno triplanar: color de bioma (vértice) + roca en pendientes, arena en la orilla y nieve en cumbres.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D patches : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float sea_level = -2.0;
#include "res://scripts/world/wet.gdshaderinc"

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float tri(sampler2D t, vec3 p, vec3 w, float s) {
	return texture(t, p.yz * s).r * w.x + texture(t, p.xz * s).r * w.y + texture(t, p.xy * s).r * w.z;
}

void fragment() {
	vec3 n = normalize(wnormal);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	float g = tri(grain, wpos, w, 0.23);
	float fine = tri(grain, wpos, w, 1.1);
	float big = tri(patches, wpos, w, 0.011);
	vec3 col = pow(COLOR.rgb, vec3(1.9));  // los colores de vértice vienen en sRGB
	col *= 0.72 + g * 0.40 + fine * 0.22;
	col = mix(col, col * vec3(1.25, 1.15, 0.80), smoothstep(0.52, 0.75, big) * 0.6);
	float slope = 1.0 - n.y;
	vec3 rock = vec3(0.17, 0.15, 0.13) * (0.6 + g * 0.7 + tri(patches, wpos, w, 0.09) * 0.4);
	rock *= 0.92 + 0.16 * smoothstep(0.3, 0.7, abs(fract(wpos.y * 0.09 + big * 1.4 + g * 0.5) * 2.0 - 1.0));
	float rk = smoothstep(0.16, 0.34, slope + (big - 0.5) * 0.12);
	col = mix(col, rock, rk);
	float sand = 1.0 - smoothstep(sea_level + 1.2, sea_level + 2.8, wpos.y + (g - 0.5) * 1.2);
	col = mix(col, vec3(0.55, 0.43, 0.24) * (0.8 + fine * 0.35), sand * (1.0 - rk * 0.6));
	float snow = smoothstep(92.0, 112.0, wpos.y + (big - 0.5) * 30.0) * (1.0 - smoothstep(0.28, 0.5, slope));
	col = mix(col, vec3(0.82, 0.86, 0.92), snow);
	col *= 1.0 - 0.28 * wetness;
	// barro con charcos turbios en el llano sin vegetación espesa
	float water = 0.0;
	float mud = 0.0;
	if (puddle_depth > 0.01 && n.y > 0.985 && snow < 0.5) {
		float green = clamp((col.g - col.r) * 9.0, 0.0, 1.0);
		float nz = puddle_noise(wpos.xz) - green * 0.11;
		float level = 0.82 - puddle_depth * 0.40;
		water = smoothstep(level, level + 0.035, nz);
		mud = smoothstep(level - 0.12, level, nz);
		col = mix(col, col * vec3(0.55, 0.45, 0.36), mud);
		col = mix(col, vec3(0.075, 0.048, 0.026), water * 0.85);
	}
	ALBEDO = col;
	NORMAL_MAP = mix(texture(bump, wpos.xz * 0.19).rgb, vec3(0.5, 0.5, 1.0), water);
	NORMAL_MAP_DEPTH = 0.7;
	ROUGHNESS = mix(mix(mix(mix(0.96, 0.6, snow), 0.45, wetness), 0.3, mud * wetness), 0.14, water);
	SPECULAR = mix(0.25, 0.5, water);
}
