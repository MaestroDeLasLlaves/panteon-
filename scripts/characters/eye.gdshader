shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Ojo: esclerótica con venas, iris con fibras y profundidad bajo la córnea, pupila y reflejo húmedo.
// UV = proyección frontal del globo (0.5, 0.5 = centro de la pupila; radio 0.5 = radio del ojo).

uniform vec3 iris_color : source_color = vec3(0.35, 0.23, 0.13);
uniform float iris_radius = 0.46;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	// el iris está hundido respecto a la córnea: se desplaza según el ángulo de la mirada
	vec3 v = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), max(dot(VIEW, NORMAL), 0.45));
	vec2 q = p - v.xy / v.z * 0.10 * (1.0 - smoothstep(iris_radius * 0.8, iris_radius * 1.1, r));
	float d = length(q) / iris_radius;
	float ang = atan(q.y, q.x);

	float vein = pow(max(0.0, 1.0 - abs(vnoise(vec2(ang * 9.0, r * 5.0)) - 0.5) * 9.0), 3.0) * smoothstep(0.55, 0.95, r);
	vec3 sclera = mix(vec3(0.62, 0.58, 0.55), vec3(0.45, 0.30, 0.28), smoothstep(0.45, 1.05, r));
	sclera = mix(sclera, vec3(0.45, 0.10, 0.09), vein * 0.35);

	float fib = vnoise(vec2(ang * 22.0, d * 2.5)) * 0.6 + vnoise(vec2(ang * 55.0, d * 7.0)) * 0.4;
	vec3 iris = iris_color * (0.45 + fib * 1.1);
	iris = mix(iris * 1.5 + vec3(0.02, 0.012, 0.0), iris, smoothstep(0.30, 0.60, d));
	iris = mix(iris, iris_color * 0.18, smoothstep(0.74, 1.0, d));
	iris *= 0.75 + 0.35 * smoothstep(-0.8, 0.9, -q.y / iris_radius); // la luz entra por arriba y sale por abajo

	vec3 c = mix(iris, vec3(0.004), 1.0 - smoothstep(0.31, 0.37, d));
	c = mix(c, sclera, smoothstep(0.94, 1.06, length(p) / iris_radius));
	ALBEDO = c * mix(0.35, 1.0, COLOR.r);
	ROUGHNESS = mix(0.04, 0.16, smoothstep(0.5, 0.8, r));
	SPECULAR = 0.55;
	CLEARCOAT = 0.8;
	CLEARCOAT_ROUGHNESS = 0.03;
}
