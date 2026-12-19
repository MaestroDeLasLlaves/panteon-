shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Ramilletes de hojas: tarjeta recortada por alfa, color por vértice y viento.

global uniform float wind;
uniform sampler2D card : source_color, filter_linear_mipmap, repeat_disable;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = max(VERTEX.y - 0.15, 0.0) * (0.01 + wind * 0.045);
	float gust = sin(TIME * (1.2 + wind * 2.0) + at.x * 0.23 + at.z * 0.19);
	float flutter = sin(TIME * 4.1 + at.x * 2.1 + at.y * 1.7 + at.z * 2.6) * (0.012 + 0.05 * wind);
	vec3 push = vec3(gust + 0.6 * wind, 0.0, gust * 0.5) * min(bend, 0.35);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push + vec3(flutter, flutter * 0.6, -flutter) * UV.y;
}

void fragment() {
	vec4 t = texture(card, UV);
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * t.rgb * 1.5;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	// la normal de la copa manda: las caras traseras no se oscurecen
	NORMAL = NORMAL * (FRONT_FACING ? 1.0 : -1.0);
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
	BACKLIGHT = ALBEDO * 0.45;
}
