shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Pelo por mechones: recorte por el alfa de las hebras y doble brillo anisótropo (Kajiya-Kay).
// Color de vértice: r = tono del mechón / 2, a = densidad. UV.y recorre el mechón.

uniform sampler2D strands : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 hair_color : source_color = vec3(0.17, 0.11, 0.07);
uniform float cutoff = 0.32;
uniform float shine = 1.0;

varying vec3 strand_dir;
varying float strand_id;

void fragment() {
	vec4 t = texture(strands, UV);
	float tone = COLOR.r * 2.0;
	ALBEDO = hair_color * tone * (0.55 + t.r * 0.95);
	// los mipmaps diluyen el alfa de las hebras finas: se compensa con la distancia
	float lod = max(0.0, log2(max(length(dFdx(UV)), length(dFdy(UV))) * 512.0));
	ALPHA = t.a * COLOR.a * (1.0 + lod * 0.11);
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	ROUGHNESS = 0.55;
	SPECULAR = 0.25;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	strand_dir = normalize(BINORMAL);
	strand_id = t.r + tone;
}

void light() {
	float wrap = clamp(dot(NORMAL, LIGHT) * 0.65 + 0.35, 0.0, 1.0);
	vec3 h = normalize(LIGHT + VIEW);
	float jitter = (strand_id - 1.6) * 0.18;
	float a = dot(normalize(strand_dir + NORMAL * (0.08 + jitter)), h);
	float b = dot(normalize(strand_dir + NORMAL * (-0.22 + jitter)), h);
	float s1 = pow(sqrt(max(0.0, 1.0 - a * a)), 140.0);
	float s2 = pow(sqrt(max(0.0, 1.0 - b * b)), 42.0);
	DIFFUSE_LIGHT += wrap * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += (vec3(s1) * 0.11 + ALBEDO * s2 * 0.9) * shine * wrap * ATTENUATION * LIGHT_COLOR / PI;
}
