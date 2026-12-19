shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Color por vértice / instancia. El material estándar equivalente sale negro con SSAO apagado (preset Bajo).

uniform float rough = 0.8;
uniform float metal = 0.0;

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = rough;
	METALLIC = metal;
}
