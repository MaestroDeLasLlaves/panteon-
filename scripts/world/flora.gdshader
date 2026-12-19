shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Vegetación: color por vértice, moteado de hojas y balanceo con el viento (más arriba, más se mueve).

global uniform float wind;
uniform sampler2D leaves : source_color, repeat_enable, filter_linear_mipmap;

varying vec3 local;

void vertex() {
	local = VERTEX;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = max(VERTEX.y - 0.15, 0.0) * (0.01 + wind * 0.045);
	float gust = sin(TIME * (1.2 + wind * 2.0) + at.x * 0.23 + at.z * 0.19);
	float flutter = sin(TIME * 5.3 + at.x * 2.1 + at.y * 1.7 + at.z * 2.6) * 0.3 * wind;
	// en espacio del mundo, para que todos se inclinen hacia el mismo lado
	vec3 push = vec3(gust + 0.6 * wind + flutter, 0.0, gust * 0.5 + flutter) * min(bend, 0.35);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
}

void fragment() {
	float n = texture(leaves, local.xz * 0.8 + local.y * 0.37).r;
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * n * 1.05;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
	BACKLIGHT = ALBEDO * 0.25;
}