shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_disabled;
// Sombra de raíces pegada al cráneo: nacimiento del pelo difuminado (patillas, nuca y degradados).

uniform sampler2D strands : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 hair_color : source_color = vec3(0.17, 0.11, 0.07);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float grain = texture(strands, UV * vec2(19.0, 23.0)).a * 0.6 + texture(strands, UV * vec2(41.0, 17.0) + vec2(0.31, 0.57)).a * 0.6;
	ALBEDO = hair_color * (0.45 + grain * 0.35);
	// en el borde solo quedan puntos sueltos; en el centro cubre del todo
	ALPHA = smoothstep(0.0, 1.0, COLOR.a * 1.7 - 0.45 + (hash(floor(UV * 1100.0)) - 0.5) * 0.7);
	ROUGHNESS = 0.8;
}
